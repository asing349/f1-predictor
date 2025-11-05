"""
F1 Predictor - Test Set Evaluation

PURPOSE:
  Evaluate all 28 models (21 base + 7 ensembles) on completely held-out test set
  
TEST SET:
  - 2 races: 2023 Bahrain (Round 1), 2024 Chinese (Round 5)
  - 40 driver-race examples
  - NEVER used during training or hyperparameter tuning
  
METRICS:
  - Regression (position, quali_position): MAE, RMSE, R²
  - Classification (podium, points, dnf, fastest_lap, beat_teammate): F1, Precision, Recall, AUC
  
COMPARISON:
  - Test performance vs Validation performance
  - Generalization check: If test drops >20% vs val → overfitting
  - Error analysis by driver/circuit
"""

import pandas as pd
import numpy as np
import joblib
from google.cloud import storage
import json
from pathlib import Path
from sklearn.metrics import (
    mean_absolute_error, mean_squared_error, r2_score,
    f1_score, precision_score, recall_score, roc_auc_score, accuracy_score
)
import tempfile
import os
from datetime import datetime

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

# Output directory
REPORT_DIR = Path('/Users/ajitsingh/Documents/f1-predictor/data/reports')
REPORT_DIR.mkdir(parents=True, exist_ok=True)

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

def load_test_data():
    """Load test set from GCS"""
    print("\n📥 Loading test data from GCS...")
    
    # Download test parquet
    test_path = download_from_gcs(
        GCS_DATA_BUCKET,
        'splits/test_data.parquet',
        '/tmp/test_data.parquet'
    )
    
    test_df = pd.read_parquet(test_path)
    print(f"✅ Loaded {len(test_df)} test examples")
    
    # Show test set details
    print(f"\nTest Set Composition:")
    print(f"  Races: {test_df['Year'].nunique()} year(s), {test_df[['Year', 'Round']].drop_duplicates().shape[0]} race(s)")
    print(f"  Drivers: {test_df['Driver'].nunique()}")
    print(f"  Circuits: {test_df['Circuit'].nunique()}")
    
    for year, group in test_df.groupby('Year'):
        for round_num, race in group.groupby('Round'):
            circuit = race['Circuit'].iloc[0]
            count = len(race)
            print(f"    - {year} Round {round_num}: {circuit} ({count} drivers)")
    
    return test_df

def load_val_data():
    """Load validation set from GCS for comparison"""
    print("\n📥 Loading validation data from GCS (for comparison)...")
    
    val_path = download_from_gcs(
        GCS_DATA_BUCKET,
        'splits/val_data.parquet',
        '/tmp/val_data_eval.parquet'
    )
    
    val_df = pd.read_parquet(val_path)
    print(f"✅ Loaded {len(val_df)} validation examples")
    return val_df

def prepare_features(df):
    """Prepare features from data (same as training)"""
    # Get feature columns
    feature_cols = [
        c for c in df.columns
        if c not in IDENTIFIER_COLS + ALL_TARGET_COLS + [WEIGHT_COL]
    ]
    
    X = df[feature_cols].copy()
    
    # Convert categorical columns to numeric codes
    object_cols = X.select_dtypes(include=['object']).columns
    if len(object_cols) > 0:
        for col in object_cols:
            X[col] = pd.Categorical(X[col]).codes
    
    # Handle NaN features
    X = X.fillna(X.median(numeric_only=True))
    
    return X, feature_cols

def load_model(model_type, target, is_ensemble=False):
    """Load a single model from GCS"""
    if is_ensemble:
        filename = f"ensemble_{target}_v1.pkl"
    else:
        filename = f"{model_type}_{target}_v1.pkl"
    
    gcs_path = f"{GCS_MODEL_PREFIX}{filename}"
    temp_dir = tempfile.mkdtemp()
    local_path = os.path.join(temp_dir, filename)
    
    try:
        download_from_gcs(GCS_MODEL_BUCKET, gcs_path, local_path)
        model = joblib.load(local_path)
        return model
    except Exception as e:
        print(f"  ❌ Failed to load {filename}: {e}")
        return None

def calculate_metrics(y_true, y_pred, target):
    """Calculate all relevant metrics for a target"""
    metrics = {}
    
    if target in REGRESSION_TARGETS:
        # Regression metrics
        metrics['MAE'] = mean_absolute_error(y_true, y_pred)
        metrics['RMSE'] = np.sqrt(mean_squared_error(y_true, y_pred))
        metrics['R²'] = r2_score(y_true, y_pred)
    else:
        # Classification metrics
        # Ensure predictions are binary (for safety)
        y_pred_binary = (y_pred > 0.5).astype(int) if y_pred.max() <= 1.0 else y_pred.astype(int)
        
        metrics['F1'] = f1_score(y_true, y_pred_binary, zero_division=0)
        metrics['Precision'] = precision_score(y_true, y_pred_binary, zero_division=0)
        metrics['Recall'] = recall_score(y_true, y_pred_binary, zero_division=0)
        metrics['Accuracy'] = accuracy_score(y_true, y_pred_binary)
        
        # AUC (use probability predictions if available)
        try:
            if y_pred.max() <= 1.0 and y_pred.min() >= 0.0:
                metrics['AUC'] = roc_auc_score(y_true, y_pred)
            else:
                metrics['AUC'] = None
        except:
            metrics['AUC'] = None
    
    return metrics

def evaluate_target(target, test_df, val_df):
    """Evaluate all models for one target"""
    print(f"\n{'='*70}")
    print(f"EVALUATING TARGET: {target.upper()}")
    print(f"{'='*70}")
    
    # Prepare features
    X_test, feature_cols = prepare_features(test_df)
    X_val, _ = prepare_features(val_df)
    
    # Filter for valid targets
    test_valid_idx = test_df[target].notna()
    val_valid_idx = val_df[target].notna()
    
    X_test_valid = X_test[test_valid_idx]
    y_test = test_df[test_valid_idx][target].values
    
    X_val_valid = X_val[val_valid_idx]
    y_val = val_df[val_valid_idx][target].values
    
    print(f"Valid examples: {len(y_test)} test, {len(y_val)} validation")
    
    results = {
        'target': target,
        'test_count': len(y_test),
        'val_count': len(y_val),
        'models': {}
    }
    
    # Evaluate each base model
    print(f"\n📊 Evaluating base models:")
    for model_type in MODEL_TYPES:
        print(f"\n  {model_type.upper()}:")
        model = load_model(model_type, target, is_ensemble=False)
        
        if model is None:
            results['models'][model_type] = {'error': 'Failed to load'}
            continue
        
        # Predictions
        y_test_pred = model.predict(X_test_valid)
        y_val_pred = model.predict(X_val_valid)
        
        # Metrics
        test_metrics = calculate_metrics(y_test, y_test_pred, target)
        val_metrics = calculate_metrics(y_val, y_val_pred, target)
        
        # Comparison
        results['models'][model_type] = {
            'test': test_metrics,
            'validation': val_metrics,
        }
        
        # Print results
        if target in REGRESSION_TARGETS:
            print(f"    Test:       MAE={test_metrics['MAE']:.4f}, RMSE={test_metrics['RMSE']:.4f}, R²={test_metrics['R²']:.4f}")
            print(f"    Validation: MAE={val_metrics['MAE']:.4f}, RMSE={val_metrics['RMSE']:.4f}, R²={val_metrics['R²']:.4f}")
            mae_diff = ((test_metrics['MAE'] - val_metrics['MAE']) / val_metrics['MAE']) * 100
            print(f"    Generalization: {mae_diff:+.1f}% vs validation")
        else:
            print(f"    Test:       F1={test_metrics['F1']:.4f}, Precision={test_metrics['Precision']:.4f}, Recall={test_metrics['Recall']:.4f}")
            print(f"    Validation: F1={val_metrics['F1']:.4f}, Precision={val_metrics['Precision']:.4f}, Recall={val_metrics['Recall']:.4f}")
            f1_diff = ((test_metrics['F1'] - val_metrics['F1']) / val_metrics['F1']) * 100 if val_metrics['F1'] > 0 else 0
            print(f"    Generalization: {f1_diff:+.1f}% vs validation")
    
    # Evaluate ensemble model
    print(f"\n  ENSEMBLE:")
    ensemble = load_model(None, target, is_ensemble=True)
    
    if ensemble is None:
        results['models']['ensemble'] = {'error': 'Failed to load'}
    else:
        y_test_pred = ensemble.predict(X_test_valid)
        y_val_pred = ensemble.predict(X_val_valid)
        
        test_metrics = calculate_metrics(y_test, y_test_pred, target)
        val_metrics = calculate_metrics(y_val, y_val_pred, target)
        
        results['models']['ensemble'] = {
            'test': test_metrics,
            'validation': val_metrics,
        }
        
        if target in REGRESSION_TARGETS:
            print(f"    Test:       MAE={test_metrics['MAE']:.4f}, RMSE={test_metrics['RMSE']:.4f}, R²={test_metrics['R²']:.4f}")
            print(f"    Validation: MAE={val_metrics['MAE']:.4f}, RMSE={val_metrics['RMSE']:.4f}, R²={val_metrics['R²']:.4f}")
            mae_diff = ((test_metrics['MAE'] - val_metrics['MAE']) / val_metrics['MAE']) * 100
            print(f"    Generalization: {mae_diff:+.1f}% vs validation")
        else:
            print(f"    Test:       F1={test_metrics['F1']:.4f}, Precision={test_metrics['Precision']:.4f}, Recall={test_metrics['Recall']:.4f}")
            print(f"    Validation: F1={val_metrics['F1']:.4f}, Precision={val_metrics['Precision']:.4f}, Recall={val_metrics['Recall']:.4f}")
            f1_diff = ((test_metrics['F1'] - val_metrics['F1']) / val_metrics['F1']) * 100 if val_metrics['F1'] > 0 else 0
            print(f"    Generalization: {f1_diff:+.1f}% vs validation")
    
    return results

def generate_summary_report(all_results):
    """Generate comprehensive summary report"""
    print(f"\n{'='*70}")
    print(f"TEST SET EVALUATION SUMMARY")
    print(f"{'='*70}\n")
    
    summary = {
        'evaluation_date': datetime.now().isoformat(),
        'test_set_size': None,
        'targets': {}
    }
    
    for target, results in all_results.items():
        print(f"\n{target.upper()}:")
        print(f"  Test examples: {results['test_count']}")
        print(f"  Validation examples: {results['val_count']}")
        
        target_summary = {
            'test_count': results['test_count'],
            'val_count': results['val_count'],
            'models': {}
        }
        
        best_test_model = None
        best_test_score = None
        
        for model_name, model_results in results['models'].items():
            if 'error' in model_results:
                print(f"  {model_name}: ERROR - {model_results['error']}")
                continue
            
            test_metrics = model_results['test']
            val_metrics = model_results['validation']
            
            # Store results
            target_summary['models'][model_name] = {
                'test': test_metrics,
                'validation': val_metrics,
            }
            
            # Determine if this is best test model
            if target in REGRESSION_TARGETS:
                if best_test_score is None or test_metrics['MAE'] < best_test_score:
                    best_test_score = test_metrics['MAE']
                    best_test_model = model_name
            else:
                if best_test_score is None or test_metrics['F1'] > best_test_score:
                    best_test_score = test_metrics['F1']
                    best_test_model = model_name
        
        if best_test_model:
            print(f"  ✅ Best performer: {best_test_model}")
        
        summary['targets'][target] = target_summary
    
    return summary

def save_report(summary, all_results):
    """Save detailed report to file and GCS"""
    timestamp = datetime.now().strftime("%Y%m%d_%H%M%S")
    
    # Save JSON report
    json_file = REPORT_DIR / f"test_evaluation_{timestamp}.json"
    with open(json_file, 'w') as f:
        json.dump(summary, f, indent=2)
    print(f"\n✅ Saved JSON report: {json_file}")
    
    # Save detailed text report
    txt_file = REPORT_DIR / f"test_evaluation_{timestamp}.txt"
    with open(txt_file, 'w') as f:
        f.write("="*80 + "\n")
        f.write("F1 PREDICTOR - TEST SET EVALUATION REPORT\n")
        f.write("="*80 + "\n\n")
        f.write(f"Generated: {datetime.now().isoformat()}\n")
        f.write(f"Test Set: 2 races, {len(all_results.values())} targets evaluated\n\n")
        
        for target in TARGETS:
            if target not in all_results:
                continue
            
            results = all_results[target]
            f.write(f"\n{'='*80}\n")
            f.write(f"TARGET: {target.upper()}\n")
            f.write(f"{'='*80}\n")
            f.write(f"Test examples: {results['test_count']}\n")
            f.write(f"Validation examples: {results['val_count']}\n\n")
            
            for model_name in ['xgboost', 'lightgbm', 'randomforest', 'ensemble']:
                if model_name not in results['models']:
                    continue
                
                model_results = results['models'][model_name]
                
                if 'error' in model_results:
                    f.write(f"{model_name.upper()}: ERROR - {model_results['error']}\n\n")
                    continue
                
                f.write(f"{model_name.upper()}:\n")
                
                test_metrics = model_results['test']
                val_metrics = model_results['validation']
                
                if target in REGRESSION_TARGETS:
                    f.write(f"  Test:       MAE={test_metrics['MAE']:.4f}, RMSE={test_metrics['RMSE']:.4f}, R²={test_metrics['R²']:.4f}\n")
                    f.write(f"  Validation: MAE={val_metrics['MAE']:.4f}, RMSE={val_metrics['RMSE']:.4f}, R²={val_metrics['R²']:.4f}\n")
                    mae_diff = ((test_metrics['MAE'] - val_metrics['MAE']) / val_metrics['MAE']) * 100
                    generalization = "✅ GOOD" if abs(mae_diff) <= 10 else "⚠️ CAUTION" if abs(mae_diff) <= 20 else "❌ OVERFIT"
                    f.write(f"  Generalization: {mae_diff:+.1f}% {generalization}\n\n")
                else:
                    f.write(f"  Test:       F1={test_metrics['F1']:.4f}, Precision={test_metrics['Precision']:.4f}, Recall={test_metrics['Recall']:.4f}, Accuracy={test_metrics['Accuracy']:.4f}\n")
                    f.write(f"  Validation: F1={val_metrics['F1']:.4f}, Precision={val_metrics['Precision']:.4f}, Recall={val_metrics['Recall']:.4f}, Accuracy={val_metrics['Accuracy']:.4f}\n")
                    f1_diff = ((test_metrics['F1'] - val_metrics['F1']) / val_metrics['F1']) * 100 if val_metrics['F1'] > 0 else 0
                    generalization = "✅ GOOD" if abs(f1_diff) <= 10 else "⚠️ CAUTION" if abs(f1_diff) <= 20 else "❌ OVERFIT"
                    f.write(f"  Generalization: {f1_diff:+.1f}% {generalization}\n\n")
    
    print(f"✅ Saved text report: {txt_file}")
    
    # Upload to GCS
    print(f"\n📤 Uploading reports to GCS...")
    client = storage.Client()
    bucket = client.bucket(GCS_DATA_BUCKET)
    
    for file_path in [json_file, txt_file]:
        blob_path = f"reports/{file_path.name}"
        blob = bucket.blob(blob_path)
        blob.upload_from_filename(str(file_path))
        print(f"✅ Uploaded: {blob_path}")

# ============================================================================
# MAIN
# ============================================================================

def main():
    print("\n" + "="*70)
    print("F1 PREDICTOR - TEST SET EVALUATION")
    print("="*70)
    
    # Load data
    test_df = load_test_data()
    val_df = load_val_data()
    
    # Evaluate each target
    all_results = {}
    for target in TARGETS:
        results = evaluate_target(target, test_df, val_df)
        all_results[target] = results
    
    # Generate summary
    summary = generate_summary_report(all_results)
    
    # Save reports
    save_report(summary, all_results)
    
    print(f"\n{'='*70}")
    print(f"✅ EVALUATION COMPLETE")
    print(f"{'='*70}")
    print(f"\nReports saved to: {REPORT_DIR}")
    print(f"Also uploaded to GCS: gs://{GCS_DATA_BUCKET}/reports/")

if __name__ == "__main__":
    main()