"""
F1 Predictor - Single Model Training Script

PURPOSE:
  Trains ONE model for ONE target using Optuna hyperparameter optimization
  
DATA FLOW:
  1. Load training data from GCS (gs://f1-predictor-data/splits/)
  2. Train model locally on your Mac
  3. Save trained model to GCS (gs://f1-predictor-models/)

USAGE:
  python train_model.py --target position --model-type xgboost --n-trials 30

TARGETS:
  - position: Race finishing position (1-20)
  - podium: Podium finish (binary)
  - points: Points finish (binary)
  - dnf: Did not finish (binary)
  - quali_position: Qualifying position (1-20)
  - fastest_lap: Fastest lap (binary)
  - beat_teammate: Beat teammate (binary)

MODEL TYPES:
  - xgboost: Gradient boosting (primary)
  - lightgbm: Light gradient boosting (faster alternative)
  - randomforest: Random forest (baseline)
"""

import argparse
import json
import os
import pandas as pd
import numpy as np
from sklearn.metrics import mean_absolute_error, f1_score, accuracy_score
from sklearn.ensemble import RandomForestRegressor, RandomForestClassifier
import xgboost as xgb
import lightgbm as lgb
import optuna
from optuna.pruners import MedianPruner
import joblib
from google.cloud import storage

# ============================================================================
# CONFIGURATION
# ============================================================================

# GCS Paths
GCS_DATA_BUCKET = 'f1-predictor-data'
GCS_MODEL_BUCKET = 'f1-predictor-models'
GCS_TRAIN_PATH = f'gs://{GCS_DATA_BUCKET}/splits/train_data.parquet'
GCS_VAL_PATH = f'gs://{GCS_DATA_BUCKET}/splits/val_data.parquet'

# Local temporary storage
LOCAL_MODEL_DIR = '/tmp/models'

# Column definitions
IDENTIFIER_COLS = ['Year', 'Round', 'Circuit', 'Driver', 'Team']
TARGET_COLS = [
    'position', 'podium', 'points', 'dnf',
    'quali_position', 'quali_top10',
    'fastest_lap', 'beat_teammate', 'position_change'
]
WEIGHT_COL = 'sample_weight'

# Target configurations (type, metric, optimization direction, goal)
TARGET_CONFIG = {
    'position': {
        'type': 'regression',
        'metric': 'mae',
        'direction': 'minimize',
        'goal': 3.0,
        'description': 'Race finishing position (1-20)'
    },
    'podium': {
        'type': 'classification',
        'metric': 'f1',
        'direction': 'maximize',
        'goal': 0.65,
        'description': 'Podium finish (top 3)'
    },
    'points': {
        'type': 'classification',
        'metric': 'f1',
        'direction': 'maximize',
        'goal': 0.70,
        'description': 'Points finish (top 10)'
    },
    'dnf': {
        'type': 'classification',
        'metric': 'f1',
        'direction': 'maximize',
        'goal': 0.60,
        'description': 'Did not finish'
    },
    'quali_position': {
        'type': 'regression',
        'metric': 'mae',
        'direction': 'minimize',
        'goal': 2.5,
        'description': 'Qualifying position (1-20)'
    },
    'fastest_lap': {
        'type': 'classification',
        'metric': 'f1',
        'direction': 'maximize',
        'goal': 0.60,
        'description': 'Fastest lap in race'
    },
    'beat_teammate': {
        'type': 'classification',
        'metric': 'accuracy',
        'direction': 'maximize',
        'goal': 0.70,
        'description': 'Finish ahead of teammate'
    },
}

# ============================================================================
# DATA LOADING
# ============================================================================

def load_data_from_gcs():
    """
    Load training and validation data from Google Cloud Storage
    
    Returns:
        train_df: Training dataframe (2,638 rows)
        val_df: Validation dataframe (660 rows)
    """
    print("\n" + "="*70)
    print("LOADING DATA FROM GCS")
    print("="*70)
    print(f"Train data: {GCS_TRAIN_PATH}")
    print(f"Val data:   {GCS_VAL_PATH}")
    
    # Load from GCS (pandas can read directly from gs:// paths)
    print("\nDownloading train data...")
    train_df = pd.read_parquet(GCS_TRAIN_PATH)
    
    print("Downloading validation data...")
    val_df = pd.read_parquet(GCS_VAL_PATH)
    
    print(f"\n✅ Data loaded successfully")
    print(f"   Train: {len(train_df)} rows, {len(train_df.columns)} columns")
    print(f"   Val:   {len(val_df)} rows, {len(val_df.columns)} columns")
    
    return train_df, val_df

# ============================================================================
# DATA PREPARATION
# ============================================================================

def prepare_data(train_df, val_df, target):
    """
    Prepare data for training
    - Separate features from targets
    - Handle categorical columns
    - Filter out NaN values in target
    
    Args:
        train_df: Training dataframe
        val_df: Validation dataframe
        target: Target variable name
    
    Returns:
        X_train, y_train, weights_train, X_val, y_val, weights_val, feature_cols
    """
    print("\n" + "="*70)
    print(f"PREPARING DATA FOR TARGET: {target.upper()}")
    print("="*70)
    
    # Get feature columns (everything except identifiers, targets, weights)
    feature_cols = [
        col for col in train_df.columns
        if col not in IDENTIFIER_COLS + TARGET_COLS + [WEIGHT_COL]
    ]
    
    print(f"Total features: {len(feature_cols)}")
    
    # Filter out rows where target is NaN
    train_valid = train_df[train_df[target].notna()].copy()
    val_valid = val_df[val_df[target].notna()].copy()
    
    nan_train = len(train_df) - len(train_valid)
    nan_val = len(val_df) - len(val_valid)
    
    if nan_train > 0 or nan_val > 0:
        print(f"Filtered NaN values: {nan_train} train, {nan_val} val")
    
    print(f"Valid examples: {len(train_valid)} train, {len(val_valid)} val")
    
    # Extract features, targets, weights
    X_train = train_valid[feature_cols].copy()
    y_train = train_valid[target]
    weights_train = train_valid[WEIGHT_COL]
    
    X_val = val_valid[feature_cols].copy()
    y_val = val_valid[target]
    weights_val = val_valid[WEIGHT_COL]
    
    # Handle categorical/object columns (convert to numeric codes)
    object_cols = X_train.select_dtypes(include=['object']).columns
    
    if len(object_cols) > 0:
        print(f"\nConverting {len(object_cols)} categorical column(s) to numeric:")
        for col in object_cols:
            print(f"  - {col}")
            X_train[col] = pd.Categorical(X_train[col]).codes
            X_val[col] = pd.Categorical(X_val[col]).codes
    
    print(f"\n✅ Data prepared")
    print(f"   X_train shape: {X_train.shape}")
    print(f"   X_val shape: {X_val.shape}")
    
    return X_train, y_train, weights_train, X_val, y_val, weights_val, feature_cols

# ============================================================================
# MODEL EVALUATION
# ============================================================================

def evaluate_model(model, X_val, y_val, target_config):
    """
    Evaluate model performance on validation set
    
    Args:
        model: Trained model
        X_val: Validation features
        y_val: Validation target
        target_config: Target configuration dict
    
    Returns:
        score: Performance score (MAE or F1 or Accuracy)
    """
    y_pred = model.predict(X_val)
    
    if target_config['type'] == 'regression':
        score = mean_absolute_error(y_val, y_pred)
    elif target_config['metric'] == 'f1':
        score = f1_score(y_val, y_pred, zero_division=0)
    else:  # accuracy
        score = accuracy_score(y_val, y_pred)
    
    return score

# ============================================================================
# OPTUNA OBJECTIVE FUNCTIONS
# ============================================================================

def create_xgboost_objective(X_train, y_train, weights_train, X_val, y_val, target_config):
    """Create Optuna objective function for XGBoost"""
    
    def objective(trial):
        # Suggest hyperparameters
        params = {
            'learning_rate': trial.suggest_float('learning_rate', 0.01, 0.2, log=True),
            'max_depth': trial.suggest_int('max_depth', 3, 10),
            'n_estimators': trial.suggest_int('n_estimators', 100, 1000, step=100),
            'subsample': trial.suggest_float('subsample', 0.6, 1.0),
            'colsample_bytree': trial.suggest_float('colsample_bytree', 0.6, 1.0),
            'min_child_weight': trial.suggest_int('min_child_weight', 1, 5),
            'gamma': trial.suggest_float('gamma', 0, 0.5),
            'random_state': 42,
        }
        
        # Create model
        if target_config['type'] == 'regression':
            model = xgb.XGBRegressor(**params)
        else:
            # Add scale_pos_weight for imbalanced classification
            params['scale_pos_weight'] = trial.suggest_float('scale_pos_weight', 1, 10)
            model = xgb.XGBClassifier(**params, eval_metric='logloss')
        
        # Train
        model.fit(X_train, y_train, sample_weight=weights_train, verbose=False)
        
        # Evaluate
        score = evaluate_model(model, X_val, y_val, target_config)
        
        return score
    
    return objective

def create_lightgbm_objective(X_train, y_train, weights_train, X_val, y_val, target_config):
    """Create Optuna objective function for LightGBM"""
    
    def objective(trial):
        params = {
            'learning_rate': trial.suggest_float('learning_rate', 0.01, 0.1, log=True),
            'num_leaves': trial.suggest_int('num_leaves', 31, 127),
            'n_estimators': trial.suggest_int('n_estimators', 100, 500, step=50),
            'feature_fraction': trial.suggest_float('feature_fraction', 0.6, 1.0),
            'bagging_fraction': trial.suggest_float('bagging_fraction', 0.6, 1.0),
            'bagging_freq': 5,
            'min_data_in_leaf': trial.suggest_int('min_data_in_leaf', 20, 100),
            'lambda_l1': trial.suggest_float('lambda_l1', 0, 1.0),
            'lambda_l2': trial.suggest_float('lambda_l2', 0, 1.0),
            'random_state': 42,
            'verbose': -1,
        }
        
        if target_config['type'] == 'regression':
            model = lgb.LGBMRegressor(**params)
        else:
            params['scale_pos_weight'] = trial.suggest_float('scale_pos_weight', 1, 10)
            model = lgb.LGBMClassifier(**params)
        
        model.fit(X_train, y_train, sample_weight=weights_train)
        score = evaluate_model(model, X_val, y_val, target_config)
        
        return score
    
    return objective

def create_randomforest_objective(X_train, y_train, weights_train, X_val, y_val, target_config):
    """Create Optuna objective function for Random Forest"""
    
    def objective(trial):
        params = {
            'n_estimators': trial.suggest_int('n_estimators', 100, 500, step=50),
            'max_depth': trial.suggest_int('max_depth', 10, 30),
            'min_samples_split': trial.suggest_int('min_samples_split', 2, 10),
            'min_samples_leaf': trial.suggest_int('min_samples_leaf', 1, 4),
            'max_features': trial.suggest_categorical('max_features', ['sqrt', 'log2']),
            'random_state': 42,
        }
        
        if target_config['type'] == 'regression':
            model = RandomForestRegressor(**params)
        else:
            params['class_weight'] = trial.suggest_categorical('class_weight', ['balanced', None])
            model = RandomForestClassifier(**params)
        
        model.fit(X_train, y_train, sample_weight=weights_train)
        score = evaluate_model(model, X_val, y_val, target_config)
        
        return score
    
    return objective

# ============================================================================
# MODEL TRAINING
# ============================================================================

def train_model(args):
    """Main training function"""
    
    print("\n" + "="*70)
    print(f"F1 PREDICTOR - MODEL TRAINING")
    print("="*70)
    print(f"Target: {args.target} - {TARGET_CONFIG[args.target]['description']}")
    print(f"Model type: {args.model_type.upper()}")
    print(f"Optuna trials: {args.n_trials}")
    print(f"Goal: {TARGET_CONFIG[args.target]['metric'].upper()} {TARGET_CONFIG[args.target]['direction']} {TARGET_CONFIG[args.target]['goal']}")
    
    # Get target configuration
    target_config = TARGET_CONFIG[args.target]
    
    # Step 1: Load data from GCS
    train_df, val_df = load_data_from_gcs()
    
    # Step 2: Prepare data
    X_train, y_train, weights_train, X_val, y_val, weights_val, feature_cols = \
        prepare_data(train_df, val_df, args.target)
    
    # Step 3: Optuna hyperparameter optimization
    print("\n" + "="*70)
    print("OPTUNA HYPERPARAMETER OPTIMIZATION")
    print("="*70)
    
    study = optuna.create_study(
        direction=target_config['direction'],
        pruner=MedianPruner(),
        study_name=f"{args.target}_{args.model_type}"
    )
    
    # Create objective function
    if args.model_type == 'xgboost':
        objective = create_xgboost_objective(
            X_train, y_train, weights_train, X_val, y_val, target_config)
    elif args.model_type == 'lightgbm':
        objective = create_lightgbm_objective(
            X_train, y_train, weights_train, X_val, y_val, target_config)
    else:  # randomforest
        objective = create_randomforest_objective(
            X_train, y_train, weights_train, X_val, y_val, target_config)
    
    # Run optimization
    print(f"\nRunning {args.n_trials} trials...")
    study.optimize(objective, n_trials=args.n_trials, show_progress_bar=True)
    
    # Step 4: Show optimization results
    print("\n" + "="*70)
    print("OPTIMIZATION RESULTS")
    print("="*70)
    print(f"Best {target_config['metric'].upper()}: {study.best_value:.4f}")
    print(f"\nBest hyperparameters:")
    for key, value in study.best_params.items():
        print(f"  {key}: {value}")
    
    # Step 5: Train final model with best hyperparameters
    print("\n" + "="*70)
    print("TRAINING FINAL MODEL")
    print("="*70)
    
    best_params = study.best_params.copy()
    best_params['random_state'] = 42
    
    if args.model_type == 'xgboost':
        if target_config['type'] == 'regression':
            final_model = xgb.XGBRegressor(**best_params)
        else:
            final_model = xgb.XGBClassifier(**best_params, eval_metric='logloss')
    elif args.model_type == 'lightgbm':
        best_params['verbose'] = -1
        if target_config['type'] == 'regression':
            final_model = lgb.LGBMRegressor(**best_params)
        else:
            final_model = lgb.LGBMClassifier(**best_params)
    else:  # randomforest
        if target_config['type'] == 'regression':
            final_model = RandomForestRegressor(**best_params)
        else:
            final_model = RandomForestClassifier(**best_params)
    
    # Train final model
    final_model.fit(X_train, y_train, sample_weight=weights_train)
    
    # Evaluate final model
    final_score = evaluate_model(final_model, X_val, y_val, target_config)
    
    # Check if goal achieved
    if target_config['direction'] == 'minimize':
        success = final_score < target_config['goal']
    else:
        success = final_score > target_config['goal']
    
    print(f"\nFinal validation {target_config['metric'].upper()}: {final_score:.4f}")
    print(f"Goal: {target_config['metric'].upper()} {target_config['direction']} {target_config['goal']}")
    print(f"Status: {'✅ SUCCESS - Goal achieved!' if success else '⚠️  Below target (may still be useful)'}")
    
    # Feature importance
    if hasattr(final_model, 'feature_importances_'):
        feature_importance = pd.DataFrame({
            'feature': feature_cols,
            'importance': final_model.feature_importances_
        }).sort_values('importance', ascending=False)
        
        print(f"\nTop 10 most important features:")
        for idx, row in feature_importance.head(10).iterrows():
            print(f"  {row['feature']}: {row['importance']:.4f}")
    
    # Step 6: Save artifacts
    print("\n" + "="*70)
    print("SAVING ARTIFACTS")
    print("="*70)
    
    model_name = f"{args.model_type}_{args.target}_v1"
    
    # Create local directory
    os.makedirs(LOCAL_MODEL_DIR, exist_ok=True)
    
    # Save model locally
    model_path = f"{LOCAL_MODEL_DIR}/{model_name}.pkl"
    joblib.dump(final_model, model_path)
    print(f"✅ Model saved locally: {model_path}")
    
    # Save hyperparameters
    hyperparams = {
        'target': args.target,
        'model_type': args.model_type,
        'best_params': study.best_params,
        'validation_score': float(final_score),
        'metric': target_config['metric'],
        'n_trials': args.n_trials,
        'goal': target_config['goal'],
        'goal_achieved': success,
        'training_examples': len(X_train),
        'validation_examples': len(X_val),
        'num_features': len(feature_cols)
    }
    
    hyperparams_path = f"{LOCAL_MODEL_DIR}/{model_name}_hyperparams.json"
    with open(hyperparams_path, 'w') as f:
        json.dump(hyperparams, f, indent=2)
    print(f"✅ Hyperparameters saved locally: {hyperparams_path}")
    
    # Save feature importance
    if hasattr(final_model, 'feature_importances_'):
        importance_path = f"{LOCAL_MODEL_DIR}/{model_name}_feature_importance.json"
        feature_importance.to_json(importance_path, orient='records', indent=2)
        print(f"✅ Feature importance saved locally: {importance_path}")
    
    # Step 7: Upload to GCS
    print("\n" + "="*70)
    print("UPLOADING TO GCS")
    print("="*70)
    
    try:
        client = storage.Client()
        bucket = client.bucket(GCS_MODEL_BUCKET)
        
        # Upload model
        blob = bucket.blob(f"trained_models/{model_name}.pkl")
        blob.upload_from_filename(model_path)
        print(f"✅ Uploaded model: gs://{GCS_MODEL_BUCKET}/trained_models/{model_name}.pkl")
        
        # Upload hyperparameters
        blob = bucket.blob(f"hyperparameters/{model_name}_hyperparams.json")
        blob.upload_from_filename(hyperparams_path)
        print(f"✅ Uploaded hyperparams: gs://{GCS_MODEL_BUCKET}/hyperparameters/{model_name}_hyperparams.json")
        
        # Upload feature importance
        if hasattr(final_model, 'feature_importances_'):
            blob = bucket.blob(f"feature_importance/{model_name}_feature_importance.json")
            blob.upload_from_filename(importance_path)
            print(f"✅ Uploaded feature importance: gs://{GCS_MODEL_BUCKET}/feature_importance/{model_name}_feature_importance.json")
        
    except Exception as e:
        print(f"⚠️  Warning: Failed to upload to GCS: {e}")
        print("   Model is saved locally but not backed up to cloud")
    
    # Final summary
    print("\n" + "="*70)
    print("✅ TRAINING COMPLETE!")
    print("="*70)
    print(f"Model: {model_name}")
    print(f"Validation {target_config['metric'].upper()}: {final_score:.4f}")
    print(f"Goal: {target_config['goal']} ({'✅ Achieved' if success else '❌ Not achieved'})")
    print(f"Local: {model_path}")
    print(f"GCS: gs://{GCS_MODEL_BUCKET}/trained_models/{model_name}.pkl")

# ============================================================================
# MAIN
# ============================================================================

if __name__ == "__main__":
    parser = argparse.ArgumentParser(
        description='Train F1 prediction model with Optuna optimization',
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Examples:
  # Train XGBoost position model (quick test with 2 trials)
  python train_model.py --target position --model-type xgboost --n-trials 2
  
  # Train LightGBM podium model (full 30 trials)
  python train_model.py --target podium --model-type lightgbm --n-trials 30
  
  # Train Random Forest DNF model
  python train_model.py --target dnf --model-type randomforest --n-trials 30
        """
    )
    
    parser.add_argument(
        '--target',
        type=str,
        required=True,
        choices=list(TARGET_CONFIG.keys()),
        help='Target variable to predict'
    )
    
    parser.add_argument(
        '--model-type',
        type=str,
        required=True,
        choices=['xgboost', 'lightgbm', 'randomforest'],
        help='Model type to train'
    )
    
    parser.add_argument(
        '--n-trials',
        type=int,
        default=30,
        help='Number of Optuna trials (default: 30)'
    )
    
    args = parser.parse_args()
    
    try:
        train_model(args)
    except KeyboardInterrupt:
        print("\n\n⚠️  Training interrupted by user (Ctrl+C)")
    except Exception as e:
        print(f"\n\n❌ ERROR: {e}")
        import traceback
        traceback.print_exc()
        raise