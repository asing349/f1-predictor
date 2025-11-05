"""
Calculate baseline predictions for all 7 targets
These are the "dumb" predictions that any ML model should beat
"""

import pandas as pd
import numpy as np
from sklearn.metrics import mean_absolute_error, f1_score, accuracy_score, precision_score, recall_score
import json

# Load validation data
print("Loading validation data...")
val_df = pd.read_parquet('/tmp/val_data.parquet')
print(f"✅ Loaded {len(val_df)} validation examples")

# Check for NaN values in targets
print("\nChecking for NaN values in targets:")
for target in ['position', 'podium', 'points', 'dnf', 'quali_position', 'quali_top10', 'fastest_lap', 'beat_teammate', 'position_change']:
    nan_count = val_df[target].isna().sum()
    if nan_count > 0:
        print(f"  ⚠️  {target}: {nan_count} NaN values ({nan_count/len(val_df)*100:.1f}%)")
    else:
        print(f"  ✅ {target}: No NaN values")

baseline_results = {}

print("\n" + "="*60)
print("BASELINE MODEL PERFORMANCE")
print("="*60)

# ============================================
# TARGET 1: POSITION (Regression)
# ============================================
print("\n1. POSITION PREDICTION")
print("-"*40)

# Filter out NaN values
val_position = val_df[val_df['position'].notna()].copy()
print(f"Valid examples: {len(val_position)} (filtered {len(val_df) - len(val_position)} NaN)")

# Baseline 1: Predict mean position (10.5)
baseline_pred_mean = np.full(len(val_position), val_position['position'].mean())
mae_mean = mean_absolute_error(val_position['position'], baseline_pred_mean)
print(f"Baseline (predict mean {val_position['position'].mean():.1f}): MAE = {mae_mean:.2f}")

# Baseline 2: Predict grid position (perfect qualifying = perfect race)
mae_grid = mean_absolute_error(val_position['position'], val_position['grid_position'])
print(f"Baseline (predict grid position):        MAE = {mae_grid:.2f}")

print(f"✅ TARGET: MAE < 3.0")

baseline_results['position'] = {
    'baseline_mean': mae_mean,
    'baseline_grid': mae_grid,
    'target': 3.0,
    'metric': 'MAE'
}

# ============================================
# TARGET 2: PODIUM (Classification)
# ============================================
print("\n2. PODIUM PREDICTION")
print("-"*40)

# Filter out NaN values
val_podium = val_df[val_df['podium'].notna()].copy()
print(f"Valid examples: {len(val_podium)} (filtered {len(val_df) - len(val_podium)} NaN)")

podium_rate = val_podium['podium'].mean()
print(f"Class balance: {podium_rate*100:.1f}% podium, {(1-podium_rate)*100:.1f}% no podium")

# Baseline 1: Always predict "No" (85% negative class)
baseline_pred_no = np.zeros(len(val_podium))
acc_no = accuracy_score(val_podium['podium'], baseline_pred_no)
f1_no = f1_score(val_podium['podium'], baseline_pred_no, zero_division=0)
print(f"Baseline (always predict No):      Accuracy = {acc_no:.3f}, F1 = {f1_no:.3f}")

# Baseline 2: Predict podium if grid position <= 3
baseline_pred_grid = (val_podium['grid_position'] <= 3).astype(int)
acc_grid = accuracy_score(val_podium['podium'], baseline_pred_grid)
f1_grid = f1_score(val_podium['podium'], baseline_pred_grid)
precision_grid = precision_score(val_podium['podium'], baseline_pred_grid, zero_division=0)
recall_grid = recall_score(val_podium['podium'], baseline_pred_grid, zero_division=0)
print(f"Baseline (grid position <= 3):     Accuracy = {acc_grid:.3f}, F1 = {f1_grid:.3f}")
print(f"                                   Precision = {precision_grid:.3f}, Recall = {recall_grid:.3f}")

print(f"✅ TARGET: F1-Score > 0.65")

baseline_results['podium'] = {
    'baseline_always_no_f1': f1_no,
    'baseline_grid_f1': f1_grid,
    'baseline_grid_precision': precision_grid,
    'baseline_grid_recall': recall_grid,
    'target': 0.65,
    'metric': 'F1-Score'
}

# ============================================
# TARGET 3: POINTS (Classification)
# ============================================
print("\n3. POINTS FINISH PREDICTION")
print("-"*40)

# Filter out NaN values
val_points_data = val_df[val_df['points'].notna()].copy()
print(f"Valid examples: {len(val_points_data)} (filtered {len(val_df) - len(val_points_data)} NaN)")

points_rate = val_points_data['points'].mean()
print(f"Class balance: {points_rate*100:.1f}% points, {(1-points_rate)*100:.1f}% no points")

# Baseline: Predict points if grid position <= 10
baseline_pred_points = (val_points_data['grid_position'] <= 10).astype(int)
f1_points = f1_score(val_points_data['points'], baseline_pred_points)
acc_points = accuracy_score(val_points_data['points'], baseline_pred_points)
precision_points = precision_score(val_points_data['points'], baseline_pred_points, zero_division=0)
recall_points = recall_score(val_points_data['points'], baseline_pred_points, zero_division=0)
print(f"Baseline (grid position <= 10):    F1 = {f1_points:.3f}, Accuracy = {acc_points:.3f}")
print(f"                                   Precision = {precision_points:.3f}, Recall = {recall_points:.3f}")

print(f"✅ TARGET: F1-Score > 0.70")

baseline_results['points'] = {
    'baseline_grid_f1': f1_points,
    'baseline_grid_precision': precision_points,
    'baseline_grid_recall': recall_points,
    'baseline_grid_accuracy': acc_points,
    'target': 0.70,
    'metric': 'F1-Score'
}

# ============================================
# TARGET 4: DNF (Classification)
# ============================================
print("\n4. DNF PREDICTION")
print("-"*40)

# Filter out NaN values
val_dnf = val_df[val_df['dnf'].notna()].copy()
print(f"Valid examples: {len(val_dnf)} (filtered {len(val_df) - len(val_dnf)} NaN)")

dnf_rate = val_dnf['dnf'].mean()
print(f"Class balance: {dnf_rate*100:.1f}% DNF, {(1-dnf_rate)*100:.1f}% finish")

# Baseline 1: Always predict "No" (92% finish)
baseline_pred_no_dnf = np.zeros(len(val_dnf))
acc_no_dnf = accuracy_score(val_dnf['dnf'], baseline_pred_no_dnf)
f1_no_dnf = f1_score(val_dnf['dnf'], baseline_pred_no_dnf, zero_division=0)
print(f"Baseline (always predict No):      Accuracy = {acc_no_dnf:.3f}, F1 = {f1_no_dnf:.3f}")

# Baseline 2: Predict DNF based on driver reliability feature
# Use driver_mechanical_dnf_rate > 0.15 threshold
baseline_pred_reliability = (val_dnf['driver_mechanical_dnf_rate'] > 0.15).astype(int)
f1_reliability = f1_score(val_dnf['dnf'], baseline_pred_reliability, zero_division=0)
precision_reliability = precision_score(val_dnf['dnf'], baseline_pred_reliability, zero_division=0)
recall_reliability = recall_score(val_dnf['dnf'], baseline_pred_reliability, zero_division=0)
print(f"Baseline (driver reliability):     F1 = {f1_reliability:.3f}")
print(f"                                   Precision = {precision_reliability:.3f}, Recall = {recall_reliability:.3f}")

print(f"✅ TARGET: F1-Score > 0.60")

baseline_results['dnf'] = {
    'baseline_always_no_f1': f1_no_dnf,
    'baseline_reliability_f1': f1_reliability,
    'baseline_reliability_precision': precision_reliability,
    'baseline_reliability_recall': recall_reliability,
    'target': 0.60,
    'metric': 'F1-Score'
}

# ============================================
# TARGET 5: QUALIFYING POSITION (Regression)
# ============================================
print("\n5. QUALIFYING POSITION PREDICTION")
print("-"*40)

# Filter out NaN values
val_quali = val_df[val_df['quali_position'].notna()].copy()
print(f"Valid examples: {len(val_quali)} (filtered {len(val_df) - len(val_quali)} NaN)")

# Baseline 1: Predict mean qualifying position
baseline_pred_mean_quali = np.full(len(val_quali), val_quali['quali_position'].mean())
mae_mean_quali = mean_absolute_error(val_quali['quali_position'], baseline_pred_mean_quali)
print(f"Baseline (predict mean {val_quali['quali_position'].mean():.1f}): MAE = {mae_mean_quali:.2f}")

# Baseline 2: Predict average qualifying position per driver
quali_avg_by_driver = val_quali.groupby('Driver')['quali_position'].mean()
baseline_pred_driver_avg = val_quali['Driver'].map(quali_avg_by_driver)
mae_quali = mean_absolute_error(val_quali['quali_position'], baseline_pred_driver_avg)
print(f"Baseline (driver avg quali):         MAE = {mae_quali:.2f}")

print(f"✅ TARGET: MAE < 2.5")

baseline_results['qualifying'] = {
    'baseline_mean': mae_mean_quali,
    'baseline_driver_avg': mae_quali,
    'target': 2.5,
    'metric': 'MAE'
}

# ============================================
# TARGET 6: FASTEST LAP (Classification)
# ============================================
print("\n6. FASTEST LAP PREDICTION")
print("-"*40)

# Filter out NaN values
val_fl = val_df[val_df['fastest_lap'].notna()].copy()
print(f"Valid examples: {len(val_fl)} (filtered {len(val_df) - len(val_fl)} NaN)")

fl_rate = val_fl['fastest_lap'].mean()
print(f"Class balance: {fl_rate*100:.1f}% fastest lap, {(1-fl_rate)*100:.1f}% no fastest lap")

# Baseline 1: Always predict "No" (95% don't set FL)
baseline_pred_no_fl = np.zeros(len(val_fl))
acc_no_fl = accuracy_score(val_fl['fastest_lap'], baseline_pred_no_fl)
precision_no_fl = precision_score(val_fl['fastest_lap'], baseline_pred_no_fl, zero_division=0)
recall_no_fl = recall_score(val_fl['fastest_lap'], baseline_pred_no_fl, zero_division=0)
f1_no_fl = f1_score(val_fl['fastest_lap'], baseline_pred_no_fl, zero_division=0)
print(f"Baseline (always predict No):      Accuracy = {acc_no_fl:.3f}")
print(f"                                   Precision = {precision_no_fl:.3f}, Recall = {recall_no_fl:.3f}, F1 = {f1_no_fl:.3f}")

# Baseline 2: Top 5 finishing positions have highest chance
baseline_pred_top5 = (val_fl['position'] <= 5).astype(int)
precision_top5 = precision_score(val_fl['fastest_lap'], baseline_pred_top5, zero_division=0)
recall_top5 = recall_score(val_fl['fastest_lap'], baseline_pred_top5, zero_division=0)
f1_top5 = f1_score(val_fl['fastest_lap'], baseline_pred_top5, zero_division=0)
print(f"Baseline (finish position <= 5):   Precision = {precision_top5:.3f}, Recall = {recall_top5:.3f}, F1 = {f1_top5:.3f}")

print(f"✅ TARGET: Precision > 0.60, Recall > 0.40")

baseline_results['fastest_lap'] = {
    'baseline_always_no_precision': precision_no_fl,
    'baseline_always_no_recall': recall_no_fl,
    'baseline_top5_precision': precision_top5,
    'baseline_top5_recall': recall_top5,
    'baseline_top5_f1': f1_top5,
    'target_precision': 0.60,
    'target_recall': 0.40,
    'metric': 'Precision & Recall'
}

# ============================================
# TARGET 7: TEAMMATE BATTLE (Classification)
# ============================================
print("\n7. TEAMMATE BATTLE PREDICTION")
print("-"*40)

# Filter out rows where beat_teammate is NULL
val_with_teammate = val_df[val_df['beat_teammate'].notna()].copy()
print(f"Valid teammate battles: {len(val_with_teammate)} (out of {len(val_df)} total)")

if len(val_with_teammate) > 0:
    teammate_rate = val_with_teammate['beat_teammate'].mean()
    print(f"Class balance: {teammate_rate*100:.1f}% beat teammate, {(1-teammate_rate)*100:.1f}% lost to teammate")
    
    # Baseline 1: Random 50/50
    np.random.seed(42)
    baseline_pred_random = np.random.binomial(1, 0.5, len(val_with_teammate))
    acc_random = accuracy_score(val_with_teammate['beat_teammate'], baseline_pred_random)
    print(f"Baseline (random 50/50):           Accuracy = {acc_random:.3f}")
    
    # Baseline 2: Always predict majority class
    majority_class = int(val_with_teammate['beat_teammate'].mode()[0])
    baseline_pred_majority = np.full(len(val_with_teammate), majority_class)
    acc_majority = accuracy_score(val_with_teammate['beat_teammate'], baseline_pred_majority)
    print(f"Baseline (always predict {majority_class}):         Accuracy = {acc_majority:.3f}")
    
    print(f"✅ TARGET: Accuracy > 0.70")
    
    baseline_results['teammate'] = {
        'baseline_random_accuracy': acc_random,
        'baseline_majority_accuracy': acc_majority,
        'target': 0.70,
        'metric': 'Accuracy'
    }
else:
    print("⚠️ No valid teammate battles in validation set")
    baseline_results['teammate'] = {
        'baseline_random_accuracy': 0.5,
        'target': 0.70,
        'metric': 'Accuracy'
    }

# ============================================
# SAVE RESULTS
# ============================================
print("\n" + "="*60)
print("BASELINE CALCULATION COMPLETE")
print("="*60)

# Save to JSON
with open('/tmp/baseline_metrics.json', 'w') as f:
    json.dump(baseline_results, f, indent=2)

print("\n✅ Baseline metrics saved to /tmp/baseline_metrics.json")
print("\n📊 SUMMARY:")
print("-"*60)
print(f"Position (MAE):        Grid baseline = {baseline_results['position']['baseline_grid']:.2f}, Target < {baseline_results['position']['target']:.1f}")
print(f"Podium (F1):           Grid baseline = {baseline_results['podium']['baseline_grid_f1']:.3f}, Target > {baseline_results['podium']['target']:.2f}")
print(f"Points (F1):           Grid baseline = {baseline_results['points']['baseline_grid_f1']:.3f}, Target > {baseline_results['points']['target']:.2f}")
print(f"DNF (F1):              Reliability baseline = {baseline_results['dnf']['baseline_reliability_f1']:.3f}, Target > {baseline_results['dnf']['target']:.2f}")
print(f"Qualifying (MAE):      Driver avg baseline = {baseline_results['qualifying']['baseline_driver_avg']:.2f}, Target < {baseline_results['qualifying']['target']:.1f}")
print(f"Fastest Lap (P/R):     Top5 baseline = {baseline_results['fastest_lap']['baseline_top5_precision']:.3f}/{baseline_results['fastest_lap']['baseline_top5_recall']:.3f}, Target > {baseline_results['fastest_lap']['target_precision']:.2f}/{baseline_results['fastest_lap']['target_recall']:.2f}")
print(f"Teammate (Accuracy):   Random baseline = {baseline_results['teammate']['baseline_random_accuracy']:.3f}, Target > {baseline_results['teammate']['target']:.2f}")

print("\n🎯 All ML models must beat these baselines!")