# F1 Race Predictor

Machine learning system that predicts Formula 1 race outcomes using historical data and advanced feature engineering.

## Project Status

**MODEL TRAINING: COMPLETE ✓**

- **21 base models** trained with Optuna hyperparameter optimization
- **7 ensemble models** created via weighted averaging
- **183 engineered features** across 21 feature categories
- **3,338 training examples** from 167 races (2018-2025)
- Models deployed to Google Cloud Storage

## What It Predicts

The system predicts 7 different race outcomes:

1. **Race Position** (1-20) - MAE: 1.72 (54% better than baseline)
2. **Podium Finish** (Top 3) - F1 Score: 0.70
3. **Points Finish** (Top 10) - F1 Score: 0.88
4. **DNF Prediction** - F1 Score: 0.69
5. **Qualifying Position** (1-20) - MAE: 2.12
6. **Fastest Lap** - F1 Score: 0.67
7. **Beat Teammate** - F1 Score: 1.00

## Key Features

- **Multi-algorithm approach**: XGBoost, LightGBM, Random Forest
- **Sophisticated feature engineering**: 183 features including:
  - Driver form, reliability, circuit-specific performance
  - Team constructor trends, tire degradation patterns
  - Weather adaptation, championship pressure metrics
  - Weighted rolling averages with exponential decay
- **Temporal weighting**: Recent races emphasized over historical data
- **Rigorous evaluation**: Separate validation and test sets to prevent overfitting

## Project Structure

```
f1-predictor/
├── data/
│   ├── raw/                    # FastF1 cache and raw data
│   ├── processed/              # Clean parquet files
│   └── reports/                # Analysis outputs
├── src/
│   ├── data/                   # Data collection (FastF1, Ergast APIs)
│   ├── features/               # Feature engineering
│   ├── models/                 # Model code
│   └── utils/                  # Utilities
├── scripts/                    # Training and evaluation scripts
│   ├── discover_data.py
│   ├── clean_data.py
│   ├── validate_data.py
│   ├── prepare_training_data.py
│   ├── calculate_baselines.py
│   ├── train_model.py
│   ├── train_all_models.py
│   ├── create_ensembles.py
│   └── evaluate_on_test.py
├── queries/                    # BigQuery SQL (21 feature queries, 5,039 lines)
├── docs/                       # Detailed documentation
│   ├── F1_PROJECT_STATUS.md    # Comprehensive project status
│   └── datasets.md             # Dataset descriptions
└── requirements.txt            # Python dependencies
```

## Setup

1. Create virtual environment:
   ```bash
   python3 -m venv venv
   ```

2. Activate environment:
   ```bash
   source venv/bin/activate  # On macOS/Linux
   venv\Scripts\activate     # On Windows
   ```

3. Install dependencies:
   ```bash
   pip install -r requirements.txt
   ```

4. Set up Google Cloud credentials (for accessing trained models):
   ```bash
   gcloud auth application-default login
   ```

## Data Pipeline

1. **Data Collection**: `scripts/discover_data.py` - Collect F1 data from FastF1 API
2. **Data Cleaning**: `scripts/clean_data.py` - Clean and normalize data
3. **Data Validation**: `scripts/validate_data.py` - Quality checks
4. **Feature Engineering**: `queries/*.sql` - 21 SQL queries creating 183 features
5. **Data Preparation**: `scripts/prepare_training_data.py` - Train/val/test split

## Model Training (COMPLETED)

Training was completed using:

```bash
python scripts/train_all_models.py
```

This trained 21 models (7 targets × 3 algorithms) using:
- **Optimization**: Optuna with 30 trials per model
- **Early stopping**: After 10 trials without improvement
- **Total training time**: ~9-10 hours
- **Storage**: Models saved to GCS bucket `gs://f1-predictor-models/`

### Individual Model Training

To retrain a specific model:

```bash
python scripts/train_model.py --target position --model-type xgboost --n-trials 30
```

Available targets: `position`, `podium`, `points`, `dnf`, `quali_position`, `fastest_lap`, `beat_teammate`

Available model types: `xgboost`, `lightgbm`, `random_forest`

## Test Set Evaluation

Evaluated on 2 held-out races (40 examples):
- 2023 Bahrain Grand Prix
- 2024 Chinese Grand Prix

Run evaluation:

```bash
python scripts/evaluate_on_test.py
```

See detailed analysis in [TEST_EVALUATION_ANALYSIS.md](TEST_EVALUATION_ANALYSIS.md)

## Data Sources

- **FastF1 API**: Modern F1 telemetry and session data (2018-2025)
- **Ergast API**: Historical F1 data for validation
- **Dataset**: 167 races, 3,338 driver-race combinations

## Technology Stack

- **ML Frameworks**: XGBoost, LightGBM, scikit-learn
- **Data Processing**: pandas, numpy, pyarrow
- **Optimization**: Optuna
- **Cloud Infrastructure**: Google Cloud Storage, BigQuery, Vertex AI
- **APIs**: FastF1, Ergast

## Model Storage (Google Cloud)

All trained models are stored in GCS:

```
gs://f1-predictor-models/
├── trained_models/          # Pickled model files
├── hyperparameters/         # Optimized hyperparameters (JSON)
└── feature_importance/      # Feature importance scores (CSV)
```

## Documentation

- [F1_PROJECT_STATUS.md](docs/F1_PROJECT_STATUS.md) - Detailed project timeline and status
- [datasets.md](docs/datasets.md) - Dataset descriptions and schemas
- [TEST_EVALUATION_ANALYSIS.md](TEST_EVALUATION_ANALYSIS.md) - Test set performance analysis

## Next Steps

- [ ] API development with FastAPI (Week 6-7)
- [ ] Web dashboard with Next.js (Week 8-9)
- [ ] Production deployment (Week 10)
- [ ] V2 enhancements (post-launch)

## License

This project is for educational and research purposes.

## Contact

For questions or collaborations, please open an issue on GitHub.
