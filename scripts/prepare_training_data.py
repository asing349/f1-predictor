"""
F1 Predictor - Data Preparation Script
Uses existing TRAIN/TEST split, creates validation split, calculates sample weights
"""

import pandas as pd
import numpy as np
from google.cloud import storage
from sklearn.model_selection import train_test_split
import pyarrow.parquet as pq
import pyarrow as pa

# Configuration
BUCKET_NAME = 'f1-predictor-data'
INPUT_FILE = 'training_data.parquet'
LAMBDA_DECAY = 0.10  # Temporal decay rate
VAL_SIZE = 0.20  # 20% of TRAIN data for validation
RANDOM_STATE = 42  # For reproducibility

def load_data_from_gcs():
    """Load parquet file from GCS"""
    print("Loading data from GCS...")
    client = storage.Client()
    bucket = client.bucket(BUCKET_NAME)
    blob = bucket.blob(INPUT_FILE)
    
    # Download to temporary file
    blob.download_to_filename('/tmp/training_data.parquet')
    
    # Read parquet
    df = pd.read_parquet('/tmp/training_data.parquet')
    print(f"✅ Loaded {len(df)} rows, {len(df.columns)} columns")
    return df

def create_splits_from_existing(df):
    """
    Create splits using pre-defined test races:
    - TEST: 2023 Round 1 (Bahrain) + 2024 Round 5 (Chinese GP)
    - TRAIN: Everything else, then split into train/val (80/20)
    """
    print("\n" + "="*60)
    print("CREATING SPLITS (TEST: 2023 R1 + 2024 R5)")
    print("="*60)
    
    # Define test races (from previous BigQuery split decision)
    test_condition = ((df['Year'] == 2023) & (df['Round'] == 1)) | \
                     ((df['Year'] == 2024) & (df['Round'] == 5))
    
    # Extract TEST set
    test_df = df[test_condition].copy()
    print(f"\n✅ TEST SET:")
    print(f"   Rows: {len(test_df)}")
    print(f"   Races: {test_df.groupby(['Year', 'Round', 'Circuit']).size().reset_index()[['Year', 'Round', 'Circuit']].to_string(index=False)}")
    
    # Extract TRAIN set (everything NOT in test)
    train_full = df[~test_condition].copy()
    print(f"\n✅ TRAIN SET (full):")
    print(f"   Rows: {len(train_full)}")
    print(f"   Years: {train_full['Year'].min()}-{train_full['Year'].max()}")
    print(f"   Unique races: {len(train_full.groupby(['Year', 'Round']).size())}")
    
    # Split TRAIN into train/val (stratified by Year to maintain temporal distribution)
    print(f"\n📊 Splitting TRAIN into 80% train / 20% validation...")
    train_df, val_df = train_test_split(
        train_full,
        test_size=VAL_SIZE,
        random_state=RANDOM_STATE,
        stratify=train_full['Year']  # Keep year distribution in both splits
    )
    
    print(f"\n✅ Final splits:")
    print(f"   TRAIN:      {len(train_df)} rows (~{len(train_df)//20} races)")
    print(f"   VALIDATION: {len(val_df)} rows (~{len(val_df)//20} races)")
    print(f"   TEST:       {len(test_df)} rows ({len(test_df)//20} races)")
    
    return train_df, val_df, test_df

def calculate_sample_weights(df, current_year=2025):
    """
    Calculate temporal sample weights using exponential decay
    Formula: weight = exp(-λ × (current_year - year))
    
    Recent years weighted more heavily
    """
    print(f"\n" + "="*60)
    print(f"CALCULATING SAMPLE WEIGHTS (λ={LAMBDA_DECAY})")
    print("="*60)
    
    # Calculate weights
    df['sample_weight'] = np.exp(-LAMBDA_DECAY * (current_year - df['Year']))
    
    # Show weight distribution by year
    print("\nWeight by year:")
    weight_summary = df.groupby('Year')['sample_weight'].first().sort_index()
    for year, weight in weight_summary.items():
        multiplier = weight / weight_summary.min()
        print(f"  {year}: {weight:.3f} ({multiplier:.1f}× more important than {weight_summary.idxmin()})")
    
    print(f"\n💡 Recent races ({weight_summary.idxmax()}) are {weight_summary.max()/weight_summary.min():.1f}× more important than oldest ({weight_summary.idxmin()})")
    
    return df

def verify_feature_columns(df):
    """
    Verify we have the expected columns
    - 183 features
    - 9 targets
    - 5 identifiers (Year, Round, Circuit, Driver, Team)
    """
    print("\n" + "="*60)
    print("VERIFYING COLUMNS")
    print("="*60)
    
    # Identifiers (5 columns)
    identifier_cols = ['Year', 'Round', 'Circuit', 'Driver', 'Team']
    
    # Targets (9 columns)
    target_cols = [
        'position', 'podium', 'points', 'dnf',
        'quali_position', 'quali_top10',
        'fastest_lap', 'beat_teammate', 'position_change'
    ]
    
    # Check for split column (not in exported data, just for documentation)
    other_cols = []
    
    # Calculate feature count
    all_non_feature_cols = identifier_cols + target_cols + other_cols + ['sample_weight']
    feature_cols = [col for col in df.columns if col not in all_non_feature_cols]
    
    print(f"\n✅ Column breakdown:")
    print(f"   Features:    {len(feature_cols)} columns (expected 183)")
    print(f"   Targets:     {len(target_cols)} columns (expected 9)")
    print(f"   Identifiers: {len(identifier_cols)} columns")
    print(f"   Other:       {len(other_cols)} columns (split)")
    print(f"   Total:       {len(df.columns)} columns")
    
    # Verify all target columns exist
    missing_targets = [col for col in target_cols if col not in df.columns]
    if missing_targets:
        raise ValueError(f"ERROR: Missing target columns: {missing_targets}")
    
    if len(feature_cols) != 183:
        print(f"\n⚠️  WARNING: Expected 183 features but found {len(feature_cols)}")
        print(f"   This may be okay if features were added/removed")
    else:
        print(f"\n✅ Feature count matches expectation (183)")
    
    return feature_cols, target_cols, identifier_cols

def save_splits_to_gcs(train_df, val_df, test_df):
    """Save split datasets to GCS"""
    print("\n" + "="*60)
    print("SAVING SPLITS TO GCS")
    print("="*60)
    
    client = storage.Client()
    bucket = client.bucket(BUCKET_NAME)
    
    # Save each split
    for name, data in [('train', train_df), ('val', val_df), ('test', test_df)]:
        filename = f'/tmp/{name}_data.parquet'
        data.to_parquet(filename, index=False)
        
        blob = bucket.blob(f'splits/{name}_data.parquet')
        blob.upload_from_filename(filename)
        
        file_size_mb = len(data) * len(data.columns) * 8 / (1024 * 1024)  # rough estimate
        print(f"  ✅ {name}_data.parquet ({len(data)} rows, ~{file_size_mb:.1f} MB)")
    
    print(f"\n✅ All splits saved to gs://{BUCKET_NAME}/splits/")

def print_summary(train_df, val_df, test_df):
    """Print detailed summary statistics"""
    print("\n" + "="*60)
    print("DATA PREPARATION SUMMARY")
    print("="*60)
    
    for name, df in [('TRAIN', train_df), ('VALIDATION', val_df), ('TEST', test_df)]:
        print(f"\n{name} SET:")
        print(f"  Rows:                 {len(df)}")
        print(f"  Races:                ~{len(df) // 20}")
        print(f"  Years:                {df['Year'].min()}-{df['Year'].max()}")
        print(f"  Avg sample weight:    {df['sample_weight'].mean():.3f}")
        print(f"  Weight range:         {df['sample_weight'].min():.3f} - {df['sample_weight'].max():.3f}")
        print(f"  Avg position:         {df['position'].mean():.2f}")
        print(f"  Podiums:              {df['podium'].sum()}")
        print(f"  Points finishes:      {df['points'].sum()}")
        print(f"  DNFs:                 {df['dnf'].sum()} ({df['dnf'].sum()/len(df)*100:.1f}%)")
        print(f"  Fastest laps:         {df['fastest_lap'].sum()}")

def main():
    """Main execution"""
    print("="*60)
    print("F1 PREDICTOR - DATA PREPARATION")
    print("TEST: 2023 R1 (Bahrain) + 2024 R5 (Chinese GP)")
    print("="*60)
    
    # 1. Load data from GCS
    df = load_data_from_gcs()
    
    # 2. Use existing split column to create train/val/test
    train_df, val_df, test_df = create_splits_from_existing(df)
    
    # 3. Calculate sample weights for each split
    train_df = calculate_sample_weights(train_df, current_year=2025)
    val_df = calculate_sample_weights(val_df, current_year=2025)
    test_df = calculate_sample_weights(test_df, current_year=2025)
    
    # 4. Verify columns
    feature_cols, target_cols, identifier_cols = verify_feature_columns(train_df)
    
    # 5. Save splits to GCS
    save_splits_to_gcs(train_df, val_df, test_df)
    
    # 6. Print summary
    print_summary(train_df, val_df, test_df)
    
    print("\n" + "="*60)
    print("✅ DATA PREPARATION COMPLETE!")
    print("="*60)
    print(f"\nNext steps:")
    print(f"  1. Verify splits in GCS: gsutil ls gs://{BUCKET_NAME}/splits/")
    print(f"  2. Set up Vertex AI training environment")
    print(f"  3. Start training models (Day 2)")
    print("\nFiles saved:")
    print(f"  - gs://{BUCKET_NAME}/splits/train_data.parquet")
    print(f"  - gs://{BUCKET_NAME}/splits/val_data.parquet")
    print(f"  - gs://{BUCKET_NAME}/splits/test_data.parquet")

if __name__ == "__main__":
    main()