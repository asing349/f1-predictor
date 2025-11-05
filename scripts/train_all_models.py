"""
F1 Predictor - Batch Model Training Script

PURPOSE:
  Trains ALL 21 models (7 targets × 3 model types) sequentially
  
WHAT IT DOES:
  For each combination of (target, model_type):
    1. Calls train_model.py
    2. Waits for completion
    3. Logs results
    4. Continues to next model
  
ESTIMATED TIME:
  ~9-10 hours total for all 21 models with 30 trials each
  
RECOMMENDED USAGE:
  Run overnight or in background:
    nohup python train_all_models.py > training.log 2>&1 &
    
  Or run in terminal and monitor progress:
    python train_all_models.py

DATA FLOW:
  For each model:
    GCS (data) → Mac (training) → GCS (model storage)
"""

import subprocess
import sys
import time
import json
import os
from datetime import datetime, timedelta

# ============================================================================
# CONFIGURATION
# ============================================================================

# Training parameters
TRIALS_PER_MODEL = 30  # Number of Optuna trials (30 for production, 2 for testing)
TRAIN_SCRIPT = "scripts/train_model.py"

# All targets (7 total)
TARGETS = [
    'position',        # Race finishing position (1-20)
    'podium',          # Podium finish (binary)
    'points',          # Points finish (binary)
    'dnf',             # Did not finish (binary)
    'quali_position',  # Qualifying position (1-20)
    'fastest_lap',     # Fastest lap (binary)
    'beat_teammate',   # Beat teammate (binary)
]

# All model types (3 total)
MODEL_TYPES = [
    'xgboost',      # Gradient boosting (primary, ~30 min per model)
    'lightgbm',     # Light GBM (faster, ~20 min per model)
    'randomforest', # Random forest (baseline, ~25 min per model)
]

# Estimated time per model (minutes)
ESTIMATED_TIME = {
    'xgboost': 30,
    'lightgbm': 20,
    'randomforest': 25,
}

# ============================================================================
# HELPER FUNCTIONS
# ============================================================================

def format_duration(seconds):
    """Convert seconds to human-readable format"""
    hours = int(seconds // 3600)
    minutes = int((seconds % 3600) // 60)
    secs = int(seconds % 60)
    
    if hours > 0:
        return f"{hours}h {minutes}m {secs}s"
    elif minutes > 0:
        return f"{minutes}m {secs}s"
    else:
        return f"{secs}s"

def estimate_total_time():
    """Estimate total training time"""
    total_minutes = sum(
        ESTIMATED_TIME[model_type]
        for _ in TARGETS
        for model_type in MODEL_TYPES
    )
    return total_minutes * 60  # Convert to seconds

def train_single_model(target, model_type, trials):
    """
    Train a single model by calling train_model.py
    
    Args:
        target: Target variable name
        model_type: Model type (xgboost/lightgbm/randomforest)
        trials: Number of Optuna trials
    
    Returns:
        dict: Training result with status, duration, etc.
    """
    model_name = f"{model_type}_{target}_v1"
    
    print(f"\n{'='*70}")
    print(f"TRAINING: {model_name.upper()}")
    print(f"{'='*70}")
    print(f"Target: {target}")
    print(f"Model type: {model_type}")
    print(f"Trials: {trials}")
    print(f"Start time: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}")
    print(f"Estimated duration: ~{ESTIMATED_TIME.get(model_type, 25)} minutes")
    
    start_time = time.time()
    
    # Build command to run train_model.py
    cmd = [
        sys.executable,  # Use same Python interpreter
        TRAIN_SCRIPT,
        '--target', target,
        '--model-type', model_type,
        '--n-trials', str(trials),
    ]
    
    print(f"\nCommand: {' '.join(cmd)}\n")
    
    try:
        # Run training script
        # capture_output=False means output goes to console in real-time
        result = subprocess.run(
            cmd,
            check=True,  # Raise exception if training fails
            capture_output=False,  # Show output in real-time
            text=True
        )
        
        duration = time.time() - start_time
        
        print(f"\n{'='*70}")
        print(f"✅ SUCCESS: {model_name}")
        print(f"{'='*70}")
        print(f"Duration: {format_duration(duration)}")
        print(f"End time: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}")
        
        return {
            'model_name': model_name,
            'target': target,
            'model_type': model_type,
            'status': 'success',
            'duration_seconds': duration,
            'start_time': datetime.fromtimestamp(start_time).isoformat(),
            'end_time': datetime.now().isoformat(),
        }
        
    except subprocess.CalledProcessError as e:
        duration = time.time() - start_time
        
        print(f"\n{'='*70}")
        print(f"❌ FAILED: {model_name}")
        print(f"{'='*70}")
        print(f"Error: {e}")
        print(f"Duration: {format_duration(duration)}")
        
        return {
            'model_name': model_name,
            'target': target,
            'model_type': model_type,
            'status': 'failed',
            'duration_seconds': duration,
            'error': str(e),
            'start_time': datetime.fromtimestamp(start_time).isoformat(),
            'end_time': datetime.now().isoformat(),
        }
    
    except KeyboardInterrupt:
        duration = time.time() - start_time
        print(f"\n\n⚠️  Training interrupted by user (Ctrl+C)")
        
        return {
            'model_name': model_name,
            'target': target,
            'model_type': model_type,
            'status': 'interrupted',
            'duration_seconds': duration,
            'start_time': datetime.fromtimestamp(start_time).isoformat(),
            'end_time': datetime.now().isoformat(),
        }

def print_progress(current, total, results, start_time):
    """Print progress summary"""
    successful = sum(1 for r in results if r['status'] == 'success')
    failed = sum(1 for r in results if r['status'] == 'failed')
    interrupted = sum(1 for r in results if r['status'] == 'interrupted')
    
    elapsed = time.time() - start_time
    avg_time = elapsed / current if current > 0 else 0
    remaining = (total - current) * avg_time
    
    completion_time = datetime.now() + timedelta(seconds=remaining)
    
    print(f"\n{'#'*70}")
    print(f"# PROGRESS SUMMARY")
    print(f"{'#'*70}")
    print(f"Completed:    {current}/{total} models")
    print(f"Successful:   {successful}")
    print(f"Failed:       {failed}")
    print(f"Interrupted:  {interrupted}")
    print(f"")
    print(f"Time elapsed:    {format_duration(elapsed)}")
    print(f"Avg per model:   {format_duration(avg_time)}")
    print(f"Est. remaining:  {format_duration(remaining)}")
    print(f"Est. completion: {completion_time.strftime('%Y-%m-%d %H:%M:%S')}")
    print(f"{'#'*70}\n")

def save_training_summary(results, start_time, end_time):
    """Save training summary to JSON file"""
    successful = sum(1 for r in results if r['status'] == 'success')
    failed = sum(1 for r in results if r['status'] == 'failed')
    interrupted = sum(1 for r in results if r['status'] == 'interrupted')
    
    summary = {
        'training_session': {
            'start_time': datetime.fromtimestamp(start_time).isoformat(),
            'end_time': datetime.fromtimestamp(end_time).isoformat(),
            'duration_seconds': end_time - start_time,
            'duration_formatted': format_duration(end_time - start_time),
        },
        'configuration': {
            'trials_per_model': TRIALS_PER_MODEL,
            'num_targets': len(TARGETS),
            'num_model_types': len(MODEL_TYPES),
            'total_models': len(TARGETS) * len(MODEL_TYPES),
        },
        'results_summary': {
            'total': len(results),
            'successful': successful,
            'failed': failed,
            'interrupted': interrupted,
            'success_rate': f"{(successful / len(results) * 100):.1f}%" if results else "0%",
        },
        'model_results': results,
    }
    
    # Save locally
    os.makedirs('/tmp/models', exist_ok=True)
    summary_path = '/tmp/models/batch_training_summary.json'
    
    with open(summary_path, 'w') as f:
        json.dump(summary, f, indent=2)
    
    return summary_path, summary

# ============================================================================
# MAIN TRAINING LOOP
# ============================================================================

def main():
    """Main batch training function"""
    
    print("\n" + "="*70)
    print("F1 PREDICTOR - BATCH MODEL TRAINING")
    print("="*70)
    print(f"Start time: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}")
    print(f"")
    print(f"Configuration:")
    print(f"  Targets:        {len(TARGETS)}")
    print(f"  Model types:    {len(MODEL_TYPES)}")
    print(f"  Total models:   {len(TARGETS) * len(MODEL_TYPES)}")
    print(f"  Trials/model:   {TRIALS_PER_MODEL}")
    print(f"")
    print(f"Data flow:")
    print(f"  Load from:   GCS (gs://f1-predictor-data/splits/)")
    print(f"  Train on:    Mac (local CPU)")
    print(f"  Save to:     GCS (gs://f1-predictor-models/)")
    print(f"")
    
    est_seconds = estimate_total_time()
    est_completion = datetime.now() + timedelta(seconds=est_seconds)
    
    print(f"Estimated duration: {format_duration(est_seconds)}")
    print(f"Estimated completion: {est_completion.strftime('%Y-%m-%d %H:%M:%S')}")
    print(f"")
    print(f"Models to train:")
    for i, target in enumerate(TARGETS, 1):
        print(f"  {i}. {target} (xgboost, lightgbm, randomforest)")
    
    print(f"\n{'='*70}")
    
    # Confirmation
    response = input("\nPress ENTER to start training (or Ctrl+C to cancel): ")
    
    # Training loop
    overall_start = time.time()
    total_models = len(TARGETS) * len(MODEL_TYPES)
    current = 0
    results = []
    
    try:
        for target in TARGETS:
            for model_type in MODEL_TYPES:
                current += 1
                
                print(f"\n\n{'#'*70}")
                print(f"# MODEL {current}/{total_models}")
                print(f"{'#'*70}\n")
                
                # Train model
                result = train_single_model(target, model_type, TRIALS_PER_MODEL)
                results.append(result)
                
                # Check if interrupted
                if result['status'] == 'interrupted':
                    print("\n⚠️  Batch training interrupted by user")
                    break
                
                # Print progress
                print_progress(current, total_models, results, overall_start)
                
                # Small delay between models
                if current < total_models:
                    print("Waiting 5 seconds before next model...\n")
                    time.sleep(5)
            
            # Break outer loop if interrupted
            if results and results[-1]['status'] == 'interrupted':
                break
        
    except KeyboardInterrupt:
        print("\n\n⚠️  Batch training interrupted by user (Ctrl+C)")
    
    # Final summary
    overall_end = time.time()
    overall_duration = overall_end - overall_start
    
    successful = sum(1 for r in results if r['status'] == 'success')
    failed = sum(1 for r in results if r['status'] == 'failed')
    interrupted = sum(1 for r in results if r['status'] == 'interrupted')
    
    print("\n" + "="*70)
    print("🎉 BATCH TRAINING COMPLETE!")
    print("="*70)
    print(f"End time:        {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}")
    print(f"Total duration:  {format_duration(overall_duration)}")
    print(f"")
    print(f"Results:")
    print(f"  Total models:    {len(results)}")
    print(f"  Successful:      {successful} ✅")
    print(f"  Failed:          {failed} ❌")
    print(f"  Interrupted:     {interrupted} ⚠️")
    print(f"  Success rate:    {(successful / len(results) * 100):.1f}%" if results else "N/A")
    
    # Show failed models
    if failed > 0:
        print(f"\n❌ Failed models:")
        for r in results:
            if r['status'] == 'failed':
                print(f"   - {r['model_name']}")
    
    # Save summary
    summary_path, summary = save_training_summary(results, overall_start, overall_end)
    
    print(f"\n📄 Training summary saved:")
    print(f"   Local: {summary_path}")
    
    # Show what's in GCS
    print(f"\n📦 Trained models location:")
    print(f"   GCS: gs://f1-predictor-models/trained_models/")
    print(f"   Local: /tmp/models/")
    
    print(f"\n🎯 NEXT STEPS:")
    print(f"   1. Verify models in GCS:")
    print(f"      gsutil ls gs://f1-predictor-models/trained_models/")
    print(f"")
    print(f"   2. Create ensembles (combine models for better predictions)")
    print(f"")
    print(f"   3. Test all models on test set (2 held-out races)")
    print(f"")
    print(f"   4. Proceed to Module 5: API Development")
    print(f"")

# ============================================================================
# ENTRY POINT
# ============================================================================

if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        print("\n\n⚠️  Training interrupted by user (Ctrl+C)")
        print("Partial results may be saved in /tmp/models/")
        sys.exit(1)
    except Exception as e:
        print(f"\n\n❌ UNEXPECTED ERROR: {e}")
        import traceback
        traceback.print_exc()
        sys.exit(1)