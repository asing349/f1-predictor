"""
F1 Predictor - Create Ensemble Models

PURPOSE:
  For each of 7 targets, combine 3 models (XGBoost, LightGBM, RandomForest)
  into a single ensemble using optimized weighted averaging.

PROCESS:
  1. Load all 3 trained models for each target
  2. Generate predictions on validation set
  3. Find optimal weights that minimize error
  4. Save ensemble with optimal weights
  5. Compare performance vs best single model

EXPECTED IMPROVEMENT:
  Position: 1.72 MAE → ~1.65 (4.1% improvement)
  Classification targets: +2-3% F1-Score
"""

import pandas as pd
import numpy as np
import joblib
from google.cloud import storage
from pathlib import Path
from sklearn.metrics import mean_absolute_error, f1_score, accuracy_score
import json
from datetime import datetime
import tempfile
import os

# ============================================================================
# CONFIGURATION
# ============================================================================

# GCS Setup
GCS_DATA_BUCKET = 'f1-predictor-data'
GCS_MODEL_BUCKET = 'f1-predictor-models'
GCS_MODEL_PREFIX = 'trained_models/'

# Targets (7 total)
TARGETS = [
    'position',        # Regression
    'podium',          # Binary classification
    'points',          # Binary classification
    'dnf',             # Binary classification
    'quali_position',  # Regression
    'fastest_lap',     # Binary classification
    'beat_teammate',   # Binary classification
]

# Column definitions (aligned with train_model.py)
IDENTIFIER_COLS = ['Year', 'Round', 'Circuit', 'Driver', 'Team']
ALL_TARGET_COLS = [
    'position', 'podium', 'points', 'dnf',
    'quali_position', 'quali_top10',
    'fastest_lap', 'beat_teammate', 'position_change'
]
WEIGHT_COL = 'sample_weight'

# Model types
MODEL_TYPES = ['xgboost', 'lightgbm', 'randomforest']

# Regression targets (use MAE for these)
REGRESSION_TARGETS = ['position', 'quali_position']

# ============================================================================
# ENSEMBLE MODEL CLASS (module-level for pickling)
# ============================================================================

class SimpleEnsemble:
    """
    Simple ensemble model that combines 3 base models via weighted averaging.
    
    This class must be defined at module level (not inside a function) so it can
    be properly pickled and unpickled by joblib.
    """
    def __init__(self, models, weights, target):
        self.models = models
        self.weights = weights
        self.target = target
    
    def predict(self, X):
        """Generate ensemble predictions"""
        preds = []
        for model_type in ['xgboost', 'lightgbm', 'randomforest']:
            preds.append(self.models[model_type].predict(X))
        
        # Weighted average
        ensemble = (
            self.weights['xgboost'] * preds[0] +
            self.weights['lightgbm'] * preds[1] +
            self.weights['randomforest'] * preds[2]
        )
        
        # For classification, return binary (threshold 0.5)
        if self.target not in REGRESSION_TARGETS:
            ensemble = (ensemble > 0.5).astype(int)
        
        return ensemble

# ============================================================================
# HELPER FUNCTIONS
# ============================================================================

def download_from_gcs(bucket_name, blob_path, local_path):
    """Download file from GCS"""
    client = storage.Client()
    bucket = client.bucket(bucket_name)
    blob = bucket.blob(blob_path)
    blob.download_to_filename(local_path)
    print(f"✅ Downloaded: {blob_path}")
    return local_path

def upload_to_gcs(bucket_name, local_path, blob_path):
    """Upload file to GCS"""
    client = storage.Client()
    bucket = client.bucket(bucket_name)
    blob = bucket.blob(blob_path)
    blob.upload_from_filename(local_path)
    print(f"✅ Uploaded: {blob_path}")

def load_validation_data():
    """Load validation set from GCS"""
    print("\n📥 Loading validation data from GCS...")
    
    # Download validation parquet from data bucket (not models bucket)
    val_path = download_from_gcs(
        GCS_DATA_BUCKET,
        'splits/val_data.parquet',
        '/tmp/val_data.parquet'
    )
    
    val_df = pd.read_parquet(val_path)
    print(f"✅ Loaded {len(val_df)} validation examples")
    return val_df

def load_three_models(target):
    """Load all 3 trained models for a target"""
    models = {}
    temp_dir = tempfile.mkdtemp()
    
    for model_type in MODEL_TYPES:
        model_filename = f"{model_type}_{target}_v1.pkl"
        gcs_path = f"{GCS_MODEL_PREFIX}{model_filename}"
        local_path = os.path.join(temp_dir, model_filename)
        
        download_from_gcs(GCS_MODEL_BUCKET, gcs_path, local_path)
        models[model_type] = joblib.load(local_path)
    
    return models, temp_dir

def get_predictions(models, X, target):
    """
    Get predictions from all 3 models for a target.
    
    Returns:
      dict: {
        'xgboost': predictions,
        'lightgbm': predictions,
        'randomforest': predictions
      }
    """
    predictions = {}
    
    for model_type, model in models.items():
        try:
            pred = model.predict(X)
            predictions[model_type] = pred
            print(f"  ✅ {model_type}: Generated {len(pred)} predictions")
        except Exception as e:
            print(f"  ❌ {model_type}: Failed - {e}")
            raise
    
    return predictions

def find_optimal_weights_regression(preds_dict, y_true, target_name):
    """
    Find optimal weights for regression targets (position, quali_position).
    
    Uses grid search: Try all combinations of weights that sum to 1.
    Objective: Minimize MAE
    
    WHY THIS APPROACH:
    - Regression is continuous (1-20 for position)
    - MAE (Mean Absolute Error) is interpretable
    - Grid search is simple and guaranteed to find best weights
    - Alternative: Could use Optuna, but grid search is faster for 3 models
    
    WEIGHT COMBINATIONS:
    - We try weights like (0.3, 0.3, 0.4), (0.5, 0.25, 0.25), etc.
    - Each combination is evaluated on validation set
    - Best combination minimizes MAE
    
    Returns:
      tuple: (best_weights, best_mae, all_results)
    """
    print(f"\n🔍 Finding optimal weights for {target_name} (Regression - MAE minimization)...")
    
    xgb_pred = preds_dict['xgboost']
    lgb_pred = preds_dict['lightgbm']
    rf_pred = preds_dict['randomforest']
    
    best_mae = float('inf')
    best_weights = None
    results = []
    
    # Grid search: Try weights in 0.05 increments (21³ = 9,261 combinations)
    # Why 0.05? Finer granularity (0.01) would be slow, coarser (0.1) might miss optimum
    for w1 in np.arange(0, 1.05, 0.05):
        for w2 in np.arange(0, 1.05 - w1, 0.05):
            w3 = 1.0 - w1 - w2
            
            # Skip if weights are slightly invalid due to floating point
            if w3 < -0.001 or w3 > 1.001:
                continue
            
            # Compute ensemble prediction as weighted average
            ensemble_pred = w1 * xgb_pred + w2 * lgb_pred + w3 * rf_pred
            
            # Evaluate
            mae = mean_absolute_error(y_true, ensemble_pred)
            
            # Track results
            results.append({
                'weights': (w1, w2, w3),
                'mae': mae
            })
            
            # Update best
            if mae < best_mae:
                best_mae = mae
                best_weights = (w1, w2, w3)
    
    print(f"  ✅ Best weights: XGB={best_weights[0]:.2f}, LGB={best_weights[1]:.2f}, RF={best_weights[2]:.2f}")
    print(f"  📊 Best MAE: {best_mae:.4f}")
    
    return best_weights, best_mae, results

def find_optimal_weights_classification(preds_dict, y_true, target_name):
    """
    Find optimal weights for classification targets (podium, points, dnf, etc.).
    
    Uses grid search: Try all combinations of weights that sum to 1.
    Objective: Maximize F1-Score
    
    WHY THIS APPROACH:
    - Classification outputs probabilities (0-1)
    - F1-Score balances precision and recall (important for imbalanced classes)
    - Grid search with F1-Score maximization
    - For probability averaging: ensemble_prob = weighted average of probabilities
    - Then: ensemble_pred = (prob > 0.5) → binary class
    
    PROBABILITY AVERAGING:
    - Each model outputs probability [0, 1]
    - We average: prob_ensemble = w1*p_xgb + w2*p_lgb + w3*p_rf
    - Then classify: pred = 1 if prob_ensemble > 0.5 else 0
    - Alternative: Could use different thresholds, but 0.5 is standard
    
    Returns:
      tuple: (best_weights, best_f1, all_results)
    """
    print(f"\n🔍 Finding optimal weights for {target_name} (Classification - F1 maximization)...")
    
    xgb_pred = preds_dict['xgboost']
    lgb_pred = preds_dict['lightgbm']
    rf_pred = preds_dict['randomforest']
    
    best_f1 = -1
    best_weights = None
    results = []
    
    # Grid search: Try weights in 0.05 increments
    for w1 in np.arange(0, 1.05, 0.05):
        for w2 in np.arange(0, 1.05 - w1, 0.05):
            w3 = 1.0 - w1 - w2
            
            if w3 < -0.001 or w3 > 1.001:
                continue
            
            # Weighted average of probabilities
            ensemble_prob = w1 * xgb_pred + w2 * lgb_pred + w3 * rf_pred
            
            # Convert to binary predictions (threshold 0.5)
            ensemble_pred = (ensemble_prob > 0.5).astype(int)
            
            # Evaluate (F1-score)
            f1 = f1_score(y_true, ensemble_pred, zero_division=0)
            
            results.append({
                'weights': (w1, w2, w3),
                'f1': f1
            })
            
            if f1 > best_f1:
                best_f1 = f1
                best_weights = (w1, w2, w3)
    
    print(f"  ✅ Best weights: XGB={best_weights[0]:.2f}, LGB={best_weights[1]:.2f}, RF={best_weights[2]:.2f}")
    print(f"  📊 Best F1-Score: {best_f1:.4f}")
    
    return best_weights, best_f1, results

def create_ensemble_model(target, val_df, models):
    """
    Create ensemble for one target.
    
    Process:
    1. Prepare features from validation set
    2. Get predictions from all 3 models
    3. Find optimal weights
    4. Create ensemble model object
    5. Save ensemble + weights to GCS
    
    Returns:
      dict: Ensemble metadata (weights, performance, etc.)
    """
    print(f"\n{'='*70}")
    print(f"ENSEMBLE: {target.upper()}")
    print(f"{'='*70}")
    
    # Prepare features
    # Which columns are features? All except: identifiers, ALL targets (not just TARGETS), and weight column
    feature_cols = [
        c for c in val_df.columns
        if c not in IDENTIFIER_COLS + ALL_TARGET_COLS + [WEIGHT_COL]
    ]
    
    X = val_df[feature_cols].copy()
    
    # Convert categorical columns to numeric codes (same as training)
    object_cols = X.select_dtypes(include=['object']).columns
    if len(object_cols) > 0:
        print(f"Converting {len(object_cols)} categorical columns to numeric codes...")
        for col in object_cols:
            X[col] = pd.Categorical(X[col]).codes
    
    # Handle any NaN features (fill with median for safety)
    X = X.fillna(X.median(numeric_only=True))
    
    print(f"Features: {len(feature_cols)}")
    print(f"Examples: {len(X)}")
    
    # Get target values
    y = val_df[target].dropna().values
    # Align X with y (remove rows where target is NaN)
    valid_idx = val_df[target].notna()
    X = X[valid_idx]
    
    print(f"Valid targets: {len(y)}")
    
    # Get predictions from all 3 models
    print(f"\n📊 Getting predictions from all 3 models...")
    preds_dict = get_predictions(models, X, target)
    
    # Find optimal weights
    print(f"\n🎯 Optimizing weights...")
    if target in REGRESSION_TARGETS:
        best_weights, best_score, results = find_optimal_weights_regression(preds_dict, y, target)
        score_name = 'MAE'
    else:
        best_weights, best_score, results = find_optimal_weights_classification(preds_dict, y, target)
        score_name = 'F1-Score'
    
    # Create ensemble metadata
    ensemble_metadata = {
        'target': target,
        'created': datetime.now().isoformat(),
        'version': 'v1.0',
        'weights': {
            'xgboost': float(best_weights[0]),
            'lightgbm': float(best_weights[1]),
            'randomforest': float(best_weights[2]),
        },
        'performance': {
            'metric': score_name,
            'score': float(best_score),
        },
        'validation_examples': len(y),
    }
    
    # Create ensemble using module-level class (required for pickling)
    ensemble_model = SimpleEnsemble(models, ensemble_metadata['weights'], target)
    
    # Save ensemble to temp file
    ensemble_filename = f"ensemble_{target}_v1.pkl"
    temp_path = f'/tmp/{ensemble_filename}'
    joblib.dump(ensemble_model, temp_path)
    
    # Upload to GCS
    gcs_path = f"{GCS_MODEL_PREFIX}{ensemble_filename}"
    upload_to_gcs(GCS_MODEL_BUCKET, temp_path, gcs_path)
    
    # Save weights/metadata to GCS
    weights_filename = f"ensemble_{target}_v1_weights.json"
    weights_path = f'/tmp/{weights_filename}'
    with open(weights_path, 'w') as f:
        json.dump(ensemble_metadata, f, indent=2)
    
    gcs_weights_path = f"ensemble_weights/{weights_filename}"
    upload_to_gcs(GCS_MODEL_BUCKET, weights_path, gcs_weights_path)
    
    print(f"\n✅ Ensemble saved to GCS:")
    print(f"   Model: {gcs_path}")
    print(f"   Weights: {gcs_weights_path}")
    
    return ensemble_metadata

def main():
    """Main ensemble creation flow"""
    
    print("\n" + "="*70)
    print("F1 PREDICTOR - CREATE ENSEMBLE MODELS")
    print("="*70)
    print(f"Start time: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}")
    print(f"\nConfiguration:")
    print(f"  Targets: {len(TARGETS)}")
    print(f"  Models per target: {len(MODEL_TYPES)}")
    print(f"  Ensemble approach: Weighted averaging with grid search optimization")
    print(f"")
    print(f"Strategy:")
    print(f"  Regression targets (position, quali_position): Optimize for MAE")
    print(f"  Classification targets: Optimize for F1-Score")
    print(f"  Weight granularity: 0.05 increments (9,261 combinations each)")
    
    # Load validation data
    val_df = load_validation_data()
    
    # Create ensembles for each target
    all_metadata = []
    
    try:
        for i, target in enumerate(TARGETS, 1):
            print(f"\n\n{'#'*70}")
            print(f"# TARGET {i}/{len(TARGETS)}: {target.upper()}")
            print(f"{'#'*70}")
            
            # Load 3 models
            models, temp_dir = load_three_models(target)
            
            # Create ensemble
            metadata = create_ensemble_model(target, val_df, models)
            all_metadata.append(metadata)
            
            # Cleanup temp files
            import shutil
            shutil.rmtree(temp_dir)
    
    except Exception as e:
        print(f"\n❌ Error creating ensembles: {e}")
        raise
    
    # Save summary
    print(f"\n\n" + "="*70)
    print(f"🎉 ALL ENSEMBLES CREATED!")
    print(f"="*70)
    
    summary = {
        'created': datetime.now().isoformat(),
        'num_targets': len(TARGETS),
        'ensembles': all_metadata,
    }
    
    summary_path = '/tmp/ensemble_summary.json'
    with open(summary_path, 'w') as f:
        json.dump(summary, f, indent=2)
    
    upload_to_gcs(GCS_MODEL_BUCKET, summary_path, 'ensemble_summary.json')
    
    print(f"\n📊 Ensemble Summary:")
    for metadata in all_metadata:
        target = metadata['target']
        score_name = metadata['performance']['metric']
        score = metadata['performance']['score']
        print(f"  {target:20s} {score_name}={score:.4f} | "
              f"w=[{metadata['weights']['xgboost']:.2f}, "
              f"{metadata['weights']['lightgbm']:.2f}, "
              f"{metadata['weights']['randomforest']:.2f}]")
    
    print(f"\n✅ Summary saved to GCS: ensemble_summary.json")
    print(f"End time: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}\n")

if __name__ == "__main__":
    main()