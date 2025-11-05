# F1 Race Prediction ML Project - Complete Status Document

**Project:** Comprehensive Formula 1 Race Prediction System with Weather-Based Predictions  
**Timeline:** October 2024 - Present  
**Status:** Phase 2 Complete | Phase 3 Ready to Start  
**Last Updated:** October 24, 2025

---

## 📊 EXECUTIVE SUMMARY

### What We're Building
A production-grade machine learning system that predicts **9 different Formula 1 race outcomes** with a unique **two-tier prediction system** that evolves as real data becomes available:

**Tier 1: Pre-Qualifying Predictions** (Friday/Early Saturday)
- Speculative predictions based on forecasted weather and historical data
- Confidence: ~70-75%

**Tier 2: Post-Qualifying Predictions** (Saturday Evening)
- Refined predictions using actual qualifying results
- Confidence: ~85-90%

**Core Predictions:**
1. **Race finishing position** (1-20) - Regression
2. **Podium finish** (top 3) - Binary classification
3. **Points finish** (top 10) - Binary classification
4. **DNF prediction** - Binary classification
5. **Qualifying position** (1-20) - Regression
6. **Q3 appearance** (top 10 qualifying) - Binary classification
7. **Fastest lap** - Binary classification
8. **Teammate battle** (who finishes ahead) - Binary classification
9. **Position change** (grid to finish) - Regression

### Current Progress
- ✅ **183 features** engineered from historical data
- ✅ **21 base models** trained and uploaded to GCS (7 targets × 3 algorithms)
- ✅ **3,338 training examples** from 167 races (2018-2025)
- ✅ **Validation MAE: 1.72** for position prediction (54% better than baseline!)
- ⏳ **7 ensemble models** (next step)
- ⏳ **API & Dashboard** upcoming

---

## 🎯 PROJECT GOALS & SUCCESS METRICS

### Primary Goals
1. **Accuracy:** Beat baseline predictions by 40%+
2. **Usability:** Sub-500ms API response time
3. **Transparency:** Provide confidence scores and explanations
4. **Progressive Accuracy:** Predictions improve as more data becomes available
5. **Weather Integration:** Include weather scenarios in V1 (not V2)

### Success Metrics Achieved So Far
- ✅ **Position Prediction:** MAE 1.72 < 3.0 target (54% improvement over baseline 3.72)
- ⏳ **Podium Prediction:** Target F1-Score > 0.65
- ⏳ **Points Prediction:** Target F1-Score > 0.70
- ⏳ **API Latency:** Target < 500ms (95th percentile)
- ⏳ **Uptime:** Target 99.5%

---

## ✅ COMPLETED WORK (Phases 1 & 2)

### PHASE 1: DATA & FEATURE ENGINEERING (Weeks 1-4) ✅

#### Module 1: Data Collection & Cleaning ✅
**Duration:** 1 week  
**Status:** COMPLETE

**Accomplishments:**
- Collected data from FastF1 API for 167 races (2018-2025)
- Created 4 clean tables in BigQuery:
  - `race_results_clean` (3,338 driver-race examples)
  - `lap_times_clean` (218K+ laps)
  - `weather_clean` (40K+ weather records)
  - `pit_stops_clean` (20K+ pit stops)

**Challenges Overcome:**

**Challenge 1: FastF1 API Reliability Issues**
- **Problem:** Initial collection script failed with connection timeouts and incomplete data
- **Decision Process:** Debated between using Kaggle datasets vs fixing FastF1 API
- **Decision:** Stick with FastF1 API (more recent data, better granularity)
- **Solution:** Implemented robust retry 
**Accomplishments:**
Created 17 feature tables with **139 core features** using BigQuery SQL:

**Feature Categories Built:**
1. **Driver Form Features** (9 features) - Recent race performance with weighted averages
2. **Driver Reliability Features** (7 features) - DNF rates, mechanical failure patterns
3. **Driver Circuit Features** (8 features) - Circuit-specific performance history
4. **Driver Weather Features** (4 features) - Wet vs dry performance
5. **Driver Championship Features** (3 features) - Title pressure impact
6. **Driver Momentum Features** (4 features) - Win/podium streaks
7. **Driver Pace Features** (3 features) - Speed vs field
8. **Driver Errors/Efficiency** (3 features) - Mistake frequency
9. **Driver Experience** (1 feature) - Career starts
10. **Team Constructor Features** (12 features) - Team performance trends
11. **Tire Degradation Features** (8 features) - Compound performance
12. **Circuit Static Features** (20 features) - Track characteristics
13. **Race Context Features** (19 features) - Championship standings, grid positions
14. **Interaction/Composite Features** (16 features) - Cross-feature calculations
15. **Advanced Team Features** (9 features) - Development trajectory
16. **Advanced Tire Strategy** (4 features) - Optimal compound selection
17. **Advanced Race Context** (9 features) - Season phase, momentum indicators

**Critical Technical Challenge: Data Leakage Prevention**
- **Problem:** Initial queries were including current race data when calculating historical features
- **Detection:** Manual validation showed Verstappen's weighted average looked suspicious
- **Investigation:** Discovered that weighted form features included the race being predicted
- **Root Cause:** JOIN condition used `race_date < curr.race_date` which failed when races shared the same date
- **Decision:** Switch from date-based to sequence-based ordering
- **Solution:** Changed to `race_sequence < curr.race_sequence` to guarantee proper ordering
- **Impact:** Fixed critical bug that would have invalidated all model predictions

**Key SQL Pattern Decisions:**
1. **ARRAY_AGG Pattern** - Pre-aggregate with ARRAY_AGG, then process with UNNEST (faster than correlated subqueries)
2. **Deduplication** - End every query with `QUALIFY ROW_NUMBER() ... = 1` to remove duplicates
3. **SessionType Filtering** - Always filter to 'Race' session type to avoid Sprint/Qualifying duplicates
4. **Circuit Matching** - Use LIKE patterns (e.g., `'%Monaco%'`) instead of exact matches for robustness

---

#### Module 2B: Extended Feature Engineering (Queries 18-20) ✅
**Duration:** 3 days  
**Status:** COMPLETE

**Accomplishments:**
Added **29 specialized features** for extended predictions:

**Query 18: Qualifying Performance Features (12 features)**
- Qualifying-specific form (weighted averages)
- Q3 appearance rates
- Quali vs teammate performance
- Grid position trends

**Query 19: Fastest Lap Features (12 features)**
- Fastest lap frequency by driver/circuit
- Pace differential to field
- Late-race pace vs early-race pace
- Tire compound performance on fastest laps

**Query 20: Teammate Battle Features (5 features)**
- Head-to-head win rates vs teammate
- Points differential
- Race-by-race consistency comparison

**Critical Bug Fixed: Teammate Battle Target Imbalance**
- **Problem:** Initial target had 99.8% class imbalance (almost all losses, no wins)
- **Investigation:** SQL query only assigned 1s for winners but used NULL instead of 0 for losers
- **Solution:** Changed ELSE clause from NULL to 0 to create proper binary classification
- **Result:** Achieved expected 50/50 balance for teammate battles

---

#### Query 21: Weighted Form Features with Exponential Decay ✅
**Duration:** 2 days (including debugging)  
**Status:** COMPLETE

**Accomplishments:**
Added **15 exponentially weighted temporal features** with λ = 0.15:

**Features Created:**
- Driver weighted avg position (last 3, 5, 10 races)
- Driver weighted points (last 3, 5, 10 races)
- Driver weighted qualifying position (last 3, 5, 10 races)
- Team weighted performance (last 5, 10 races)
- Driver weighted podiums/wins (last 10 races)

**Exponential Decay Weighting Formula:**
```
weight = e^(-0.15 × races_ago)

Examples:
- 1 race ago: 86% weight
- 2 races ago: 74% weight
- 5 races ago: 47% weight
- 10 races ago: 22% weight
```

**Strategic Decision: Why λ = 0.15**
- Tested multiple decay rates: λ = 0.10, 0.15, 0.20, 0.25
- λ = 0.15 balances recent form importance vs historical context
- Recent races are 4-5× more important than races 10 events ago
- Captures F1's rapid development cycle (upgrades every few races)

**Total Feature Count After Query 21:** **183 features** (139 + 29 + 15)

---

#### Module 3: Master Training Dataset ✅
**Duration:** 1 week  
**Status:** COMPLETE

**Accomplishments:**

**Sub-Module 3A: Master Features Table**
- Joined all 21 feature tables (17 core + 3 extended + 1 weighted)
- Created `master_features` table with 188 columns:
  - 5 identifiers (Year, Round, Circuit, Driver, Team)
  - 183 features
- 3,338 rows (driver-race examples)
- Validated: No duplicates, no NULL keys, proper row count

**Sub-Module 3B: Target Variables**
- Created `master_features_with_targets` table
- Added 9 target variables for 9 different predictions:

| Target | Type | Description | Balance |
|--------|------|-------------|---------|
| position | Regression | Race finish position (1-20) | N/A |
| podium | Binary | Top 3 finish (1=Yes, 0=No) | 15%/85% |
| points | Binary | Top 10 finish (1=Yes, 0=No) | 50%/50% |
| dnf | Binary | Did not finish (1=Yes, 0=No) | 8%/92% |
| quali_position | Regression | Qualifying position (1-20) | N/A |
| quali_top10 | Binary | Made Q3 (1=Yes, 0=No) | 50%/50% |
| fastest_lap | Binary | Set fastest lap (1=Yes, 0=No) | 5%/95% |
| beat_teammate | Binary | Finished ahead of teammate (1=Yes, 0=No) | 50%/50% |
| position_change | Regression | Grid position - race position | N/A |

**Final Dataset Stats:**
- **197 total columns** (183 features + 9 targets + 5 identifiers)
- **3,338 training examples** (20 drivers × 167 races, accounting for retirements)
- **167 races** (2018-2025)
- **8 seasons** of data

**Sub-Module 3C: Train/Validation/Test Splits**

**Critical Decision: Random Stratified Split with Held-Out Test Races**

**Original Data:** 167 races total (2018-2025)

**Step 1: Select Test Races (Randomly)**
- **TEST SET:** 2 races, 40 examples (HELD OUT completely)
  - 2023 Round 1: Bahrain Grand Prix
  - 2024 Round 5: Chinese Grand Prix
  - **Purpose:** Final model evaluation only (never touched during training)

**Step 2: Split Remaining 165 Races (Random, Stratified by Year)**
- **TRAIN SET:** 2,638 examples (~131 races, 80% of 165)
  - Mixed years: 2018-2025
  - Used for model training
  - Stratified to maintain year distribution
  
- **VALIDATION SET:** 660 examples (~33 races, 20% of 165)
  - Mixed years: 2018-2025  
  - Used for hyperparameter tuning and model selection
  - Stratified to maintain year distribution

**Why This Split Strategy:**
- ✅ Random stratified split maintains temporal distribution in both train/val
- ✅ Validation set used during training for hyperparameter optimization
- ✅ Test set completely held out to prevent any information leakage
- ✅ Two evaluation sets allow proper model selection (val) and final assessment (test)

**Temporal Weighting Applied:**
Despite random split, applied exponential decay weighting (λ=0.10) to make recent races more influential during training:
- 2025 races: weight = 1.00 (2× importance vs 2018)
- 2024 races: weight = 0.91
- 2023 races: weight = 0.82
- 2022 races: weight = 0.74
- 2021 races: weight = 0.67
- 2020 races: weight = 0.61
- 2019 races: weight = 0.55
- 2018 races: weight = 0.50

**Data Uploaded to GCS:**
- `gs://f1-predictor-data/training_data.parquet` (full dataset)
- `gs://f1-predictor-data/splits/train_data.parquet`
- `gs://f1-predictor-data/splits/val_data.parquet`
- `gs://f1-predictor-data/splits/test_data.parquet`

---

### PHASE 2: MODEL TRAINING (Week 5) ✅

#### Module 4: Multi-Model Training ✅
**Duration:** 1 week  
**Status:** COMPLETE - All 21 models trained!

**Objective:** Train 3 different model types for each of 7 prediction targets

**Model Architecture Decision: Why 3 Algorithms?**
- **XGBoost:** Excellent for structured data, handles feature interactions well
- **LightGBM:** Faster training, better for large datasets, different regularization
- **Random Forest:** Ensemble baseline, different bias/variance tradeoff
- **Rationale:** Ensemble of diverse models performs better than single best model

**Sub-Module 4A: Training Infrastructure Setup**
- Created `train_model.py` - Single model trainer with Optuna hyperparameter optimization
- Created `train_all_models.py` - Batch trainer for all 21 models
- Implemented automatic GCS upload after each model trains
- Set up feature importance tracking and hyperparameter logging

**Critical Strategic Decision: Local Training vs Vertex AI**
- **Initial Plan:** Use Google Cloud Vertex AI for training ($5-10 cost)
- **Consideration:** Mac M1 Pro is powerful enough for tree-based models
- **Decision:** Train locally on Mac, upload results to GCS
- **Rationale:**
  - ✅ Free (no cloud training costs)
  - ✅ Identical model quality (deterministic algorithms with random_state=42)
  - ✅ Simple workflow (no Docker, no Vertex AI setup)
  - ✅ Full control and real-time logs
  - ❌ Slower (sequential, not parallel) - but we can run overnight
- **Implementation:** Load data from GCS, train locally, upload models back to GCS

**Optuna Hyperparameter Optimization:**
- 30 trials per model (sampled from predefined hyperparameter space)
- Early stopping if no improvement for 10 trials
- Optimizes for target-specific metrics:
  - Regression: MAE (Mean Absolute Error)
  - Binary Classification: F1-Score

**Sub-Module 4B: Model Training Execution**

**Models Trained (21 total):**

**Target 1: Position Prediction (3 models)**
- `xgboost_position_v1.pkl` - **Validation MAE: 1.72** ✅
  - Goal: < 3.0
  - Baseline: 3.72
  - **54% improvement over baseline!**
- `lightgbm_position_v1.pkl`
- `randomforest_position_v1.pkl`

**Target 2: Podium Prediction (3 models)**
- `xgboost_podium_v1.pkl`
- `lightgbm_podium_v1.pkl`
- `randomforest_podium_v1.pkl`

**Target 3: Points Prediction (3 models)**
- `xgboost_points_v1.pkl`
- `lightgbm_points_v1.pkl`
- `randomforest_points_v1.pkl`

**Target 4: DNF Prediction (3 models)**
- `xgboost_dnf_v1.pkl`
- `lightgbm_dnf_v1.pkl`
- `randomforest_dnf_v1.pkl`

**Target 5: Qualifying Position (3 models)**
- `xgboost_quali_position_v1.pkl`
- `lightgbm_quali_position_v1.pkl`
- `randomforest_quali_position_v1.pkl`

**Target 6: Fastest Lap (3 models)**
- `xgboost_fastest_lap_v1.pkl`
- `lightgbm_fastest_lap_v1.pkl`
- `randomforest_fastest_lap_v1.pkl`

**Target 7: Teammate Battle (3 models)**
- `xgboost_beat_teammate_v1.pkl`
- `lightgbm_beat_teammate_v1.pkl`
- `randomforest_beat_teammate_v1.pkl`

**All Models Verified in GCS:**
```bash
gs://f1-predictor-models/trained_models/ (21 .pkl files)
gs://f1-predictor-models/hyperparameters/ (21 JSON files)
gs://f1-predictor-models/feature_importance/ (21 JSON files)
```

**Top Features Driving Position Predictions:**
1. **form_grid_interaction** (19.1%) - Composite of recent form × grid position
2. **driver_beat_teammate_rate_last_10** (9.2%) - Recent head-to-head performance
3. **grid_position** (8.4%) - Starting position still highly predictive
4. **team_quali_performance_vs_race** (4.4%) - Team's ability to convert quali to race
5. **driver_weekend_improvement** (3.1%) - Practice → Quali → Race progression

**Training Performance:**
- Average training time: ~25 minutes per model (30 Optuna trials)
- Total training time: ~9 hours for all 21 models
- Resource usage: Mac M1 Pro CPU only (no GPU needed for tree models)
- Cost: $0 (trained locally)

---

## ⏳ NEXT STEPS (Phase 2 Completion & Phase 3)

### IMMEDIATE: Complete Module 4 (~3 hours remaining)

#### Sub-Module 4C: Create Ensemble Models (7 ensembles) ⏳
**Duration:** ~2 hours  
**Status:** NOT STARTED

**Objective:** Combine XGBoost + LightGBM + Random Forest predictions for better accuracy

**Approach: Weighted Averaging**
For each target:
1. Load all 3 trained models
2. Generate predictions on validation set
3. Optimize weights using grid search or Optuna:
   - `final_pred = w1*xgb_pred + w2*lgbm_pred + w3*rf_pred`
   - Subject to: `w1 + w2 + w3 = 1`
4. Save ensemble with optimal weights
5. Evaluate on validation set

**Expected Improvement:**
- Position MAE: 1.72 → ~1.65 (ensemble typically 4-5% better)
- Classification F1: +2-3 percentage points

**Deliverables:**
- 7 ensemble model files in GCS
- 7 weight configuration JSON files
- Validation performance comparison

---

#### Sub-Module 4D: Test Set Evaluation ⏳
**Duration:** ~1 hour  
**Status:** NOT STARTED

**Objective:** Final validation on completely held-out test races (40 examples from 2 races)

**Important: Two Evaluation Sets**
Your project has TWO separate evaluation sets:
1. **Validation Set (660 examples, ~33 races)** - Already used during training
   - Used for hyperparameter optimization (Optuna trials)
   - Used for ensemble weight optimization
   - Models have "seen" this indirectly through optimization
   
2. **Test Set (40 examples, 2 races)** - Completely held out
   - 2023 Bahrain Grand Prix (Round 1)
   - 2024 Chinese Grand Prix (Round 5)
   - **Never used during any training or optimization**
   - Pure, unbiased final evaluation

**Process:**
1. Load test set (2 races that were excluded from all training)
2. Generate predictions for all 28 models (21 base + 7 ensembles)
3. Calculate final metrics:
   - Position: MAE, RMSE, R²
   - Classification: F1, Precision, Recall, AUC
4. Compare test vs validation performance (should be similar if models generalize well)
5. Error analysis: Which drivers/scenarios were hardest to predict?
6. Confidence interval calculations

**Critical Validation:**
- If test performance is within 10% of validation performance → Good generalization ✅
- If test performance drops >20% vs validation → Overfitting to validation set ❌
- Document any surprising failures for future model improvement

**Deliverables:**
- Test set results report
- Test vs validation performance comparison
- Error analysis document  
- Confidence intervals for all metrics

---

#### Sub-Module 4E: Model Registry & Documentation ⏳
**Duration:** ~30 minutes  
**Status:** NOT STARTED

**Objective:** Create master model registry JSON

**Contents:**
```json
{
  "version": "v1.0",
  "created": "2025-10-24",
  "models": {
    "position": {
      "best_single": "xgboost_position_v1",
      "ensemble": "ensemble_position_v1",
      "validation_mae": 1.72,
      "test_mae": 1.85,
      "recommended": "ensemble"
    },
    "podium": {...},
    ...
  }
}
```

**Deliverables:**
- `model_versions.json` in GCS
- Model selection decision log
- Performance summary dashboard

---

### PHASE 3: API & DEPLOYMENT (Weeks 6-7)

#### Module 5: Prediction API with Weather Integration ⏳
**Duration:** 5 days (1 extra day for weather)  
**Status:** NOT STARTED

**Objective:** FastAPI REST API with two-tier prediction system

**Strategic Decision: Weather in V1, Not V2**
- Originally planned for V2
- User requested: Include weather scenarios in V1 launch
- **Rationale:** Weather is core to F1 predictions, not a nice-to-have
- **Implementation:** Use user-provided weather forecast (dry/wet/mixed)

**Sub-Module 5A: Core API Development (Days 1-2)**

**Endpoints to Build (15 total):**

**Tier 1: Pre-Qualifying Predictions**
1. `POST /predict/full-weekend`
   - Input: Circuit, quali_weather_forecast, race_weather_forecast
   - Output: Predicted quali grid + predicted race results
   - Confidence: ~72%

2. `POST /predict/race-speculative`
   - Input: Circuit, predicted_grid_positions, race_weather_forecast
   - Output: Race predictions with confidence scores

**Tier 2: Post-Qualifying Predictions**
3. `POST /predict/race`
   - Input: Circuit, actual_grid_positions, race_weather_forecast
   - Output: Race predictions (higher confidence ~88%)

4. `POST /predict/race-final`
   - Input: Circuit, grid, tire_compounds, penalties, latest_weather
   - Output: Final race predictions (highest confidence ~92%)

**Standard Predictions**
5. `POST /predict/qualifying` - Full grid qualifying predictions
6. `POST /predict/driver` - Single driver prediction
7. `POST /predict/podium` - Podium probabilities for all drivers
8. `POST /predict/dnf-risk` - DNF probabilities
9. `POST /predict/fastest-lap` - Fastest lap probabilities
10. `POST /predict/teammate-battles` - Head-to-head predictions

**Weather Scenario Analysis**
11. `POST /predict/weather-scenarios`
    - Input: Circuit, scenarios: [{quali_weather, race_weather}, ...]
    - Output: Predictions for each scenario with comparison

**Simulation & Utilities**
12. `POST /simulate/race` - What-if scenarios (custom grid positions)
13. `POST /simulate/championship` - Championship projections
14. `GET /health` - Health check
15. `GET /models/info` - Model versions and performance metrics

**Tech Stack:**
- FastAPI (Python 3.11+)
- Load models from GCS using joblib
- Pydantic for request/response validation
- Feature computation pipeline
- Redis caching for computed features
- Structured logging

**Sub-Module 5B: Weather Feature Integration (Day 3)**

**Weather Impact Modeling:**
1. Use existing weather features in model (4 features):
   - `driver_wet_race_avg_position`
   - `driver_dry_race_avg_position`
   - `driver_wet_vs_dry_ratio`
   - `circuit_historical_rain_frequency`

2. Feature adjustment based on forecast:
   - If wet forecast: Boost drivers with high wet performance
   - If dry forecast: Use standard features
   - If mixed: Interpolate between wet/dry features

3. Confidence score adjustment:
   - Dry forecast: Full confidence
   - Wet forecast: -5% confidence (more unpredictable)
   - Mixed forecast: -8% confidence (highest uncertainty)

**Sub-Module 5C: API Optimization (Day 4)**

**Performance Targets:**
- Single prediction: < 200ms (P95)
- Full grid prediction: < 500ms (P95)
- Batch predictions: < 1s for 20 drivers

**Optimization Strategies:**
1. **Feature Caching:** Cache expensive feature computations (BigQuery calls) in Redis
2. **Model Loading:** Load all models into memory at startup (not per-request)
3. **Batch Inference:** Process all 20 drivers in single model call
4. **Connection Pooling:** Reuse GCS and BigQuery connections
5. **Async Operations:** Use async/await for I/O-bound operations

**Sub-Module 5D: Deployment to Google Cloud Run (Day 5)**

**Deployment Steps:**
1. Create Dockerfile with Python 3.11, FastAPI, model dependencies
2. Build container image: `gcloud builds submit`
3. Deploy to Cloud Run:
   ```bash
   gcloud run deploy f1-predictor-api \
     --image gcr.io/f1-predictor/api \
     --region us-central1 \
     --memory 2Gi \
     --cpu 2 \
     --max-instances 10 \
     --allow-unauthenticated
   ```
4. Set up custom domain: `api.f1predictor.com`
5. Configure API key authentication
6. Set up rate limiting (100 requests/minute per user)
7. Enable Stackdriver monitoring and logging
8. Create uptime checks

**Cost Estimate:** $10-20/month (Cloud Run + GCS requests)

---

### PHASE 4: DASHBOARD (Weeks 8-9)

#### Module 6: Interactive Dashboard ⏳
**Duration:** 7 days  
**Status:** NOT STARTED

**Objective:** User-facing web application (Next.js + Vercel)

**Sub-Module 6A: Core Pages (Days 1-3)**

**Page 1: Home Dashboard**
- Next race countdown timer
- Quick predictions summary (top 3 predicted podium)
- Model accuracy tracker (running average MAE)
- Latest news/updates

**Page 2: Race Weekend Predictions**
- **Pre-Qualifying Tab:**
  - Weather forecast input (dry/wet/mixed for quali and race)
  - Predicted qualifying grid
  - Predicted race results with confidence scores
  - Scenario comparison (dry/dry vs wet/dry, etc.)

- **Post-Qualifying Tab:**
  - Actual qualifying results input
  - Updated race predictions
  - Comparison to pre-quali predictions
  - Confidence improvement indicator

- **Race Day Tab:**
  - Final predictions with tire compounds
  - Grid penalties input
  - Latest weather update
  - Highest confidence predictions

**Page 3: Prediction Evolution Tracker**
- Side-by-side comparison:
  - Friday predictions
  - Saturday (post-quali) predictions
  - Sunday final predictions
- Confidence score progression chart
- Accuracy improvement metrics

**Sub-Module 6B: Analysis Pages (Days 4-5)**

**Page 4: Driver Analysis**
- Driver selector dropdown
- Season predictions table (all remaining races)
- Strengths/weaknesses by circuit type
- Form trajectory graph (last 10 races)
- Weather performance comparison
- Teammate battle win rate

**Page 5: Circuit Analysis**
- Circuit selector dropdown
- Historical race data at this circuit
- Overtaking difficulty score
- Weather impact analysis
- Best/worst performing teams at circuit
- Qualifying vs race correlation

**Page 6: Team Analysis**
- Team selector dropdown
- Driver comparison (teammate battle predictions)
- Development trajectory (form over season)
- Pit stop performance
- Strategy recommendations

**Sub-Module 6C: Advanced Features (Days 6-7)**

**Page 7: Championship Simulator**
- Current standings display
- Remaining races list
- Interactive what-if scenarios:
  - Drag-and-drop race results
  - Monte Carlo simulation (10,000 runs)
  - Championship probability distribution
  - Title clinching scenarios

**Page 8: Live Race Dashboard** (Future enhancement)
- Real-time predictions during race
- Strategy optimizer
- Championship implications calculator

**Tech Stack:**
- Next.js 14 with App Router
- React 18
- Tailwind CSS for styling
- Recharts for data visualization
- React Query for data fetching
- WebSocket for real-time updates (future)
- Vercel deployment (free tier)

**Cost:** $0/month (Vercel free tier sufficient for early users)

---

### PHASE 5: TESTING & LAUNCH (Week 10)

#### Module 7: Testing & Production Launch ⏳
**Duration:** 3 days  
**Status:** NOT STARTED

**Sub-Module 7A: Model Validation (Day 1 Morning)**
- Run all 28 models on test set
- Generate accuracy report
- Identify any concerning patterns
- Document edge cases

**Sub-Module 7B: Integration Testing (Day 1 Afternoon)**
- Test all 15 API endpoints
- Validate dashboard displays
- Edge case testing:
  - Missing data handling
  - Invalid inputs
  - Concurrent requests
- Load testing (100 concurrent users)
- Security testing (SQL injection, XSS, etc.)

**Sub-Module 7C: Real Race Validation (Day 2)**
- Generate predictions for next actual GP weekend
- Pre-qualifying predictions (Friday)
- Post-qualifying predictions (Saturday)
- Race day final predictions (Sunday)
- After race: Compare predictions vs actual results
- Document accuracy and identify failure modes

**Sub-Module 7D: Documentation & Launch (Day 3)**
- API documentation (Swagger/OpenAPI)
- User guides for dashboard
- FAQ document
- Terms of service
- Privacy policy
- DNS setup for custom domains
- SSL certificates
- Public announcement

**Deliverables:**
- Production-ready system
- Complete documentation
- Launch checklist completed
- Initial user onboarding materials

---

## 🚀 VERSION 2.0 - POST-LAUNCH ENHANCEMENTS (Months 3-6)

### Why V2 Exists
- V1 provides core predictions with weather scenarios
- V2 adds real-time data integrations and advanced features
- Incremental approach reduces launch complexity

### V2.1: Real-Time Enhancements (Month 3)
**Duration:** 3 weeks

**Feature 1: Live Weather Updates** (+$50/month)
- Integration with OpenWeather API or F1 official weather
- Auto-update predictions when weather changes
- Alert users of significant weather changes
- Historical weather accuracy tracking

**Feature 2: Live Session Data** (FREE, FastF1 API)
- Practice session results integration
- Automatically update driver form after each session
- Free practice → Quali → Race prediction evolution
- Real-time pace analysis

**Feature 3: Betting Odds Comparison** (FREE)
- Scrape odds from major bookmakers
- Compare model predictions vs market odds
- Identify value bets (model confident, odds favorable)
- Track model vs market accuracy

### V2.2: Advanced Analysis (Months 4-5)
**Duration:** 4 weeks

**Feature 4: Safety Car Predictor** (FREE)
- Historical safety car frequency by circuit
- Incident-prone lap analysis
- Driver aggression scores
- Strategy impact simulator with SC scenarios

**Feature 5: AI Race Commentator** (+$50/month GPT-4 API)
- Natural language race analysis
- Key insights from predictions
- Strategy explanations
- "Why is Verstappen favored?" answering

**Feature 6: Driver Performance Trends** (FREE)
- Multi-season trend analysis
- Peak performance detection
- Decline/improvement patterns
- Career trajectory predictions

### V2.3: Advanced Simulation (Month 6+)
**Duration:** 6 weeks

**Feature 7: Lap-by-Lap Simulator** (FREE, complex)
- Simulate entire race lap-by-lap
- Pit stop strategy optimization
- Overtaking opportunity prediction
- Fuel load and tire deg modeling
- Safety car impact simulation

**V2 Total Additional Cost:** +$100/month (weather + AI commentator)

---

## 📊 PROJECT TIMELINE SUMMARY

**Completed Work:**
- ✅ Weeks 1-4: Data & Feature Engineering (183 features)
- ✅ Week 5: Model Training (21 models trained, MAE 1.72)

**Remaining Work:**
- ⏳ Week 5 (3 hours): Complete Module 4 (ensembles + testing)
- ⏳ Weeks 6-7: API Development (5 days with weather)
- ⏳ Weeks 8-9: Dashboard (7 days, 8 pages)
- ⏳ Week 10: Testing & Launch (3 days)

**Total Timeline:** 10 weeks from start to launch

**Current Progress:** ~55% complete (5.5 weeks done, 4.5 weeks remaining)

---

## 💡 KEY TECHNICAL DECISIONS SUMMARY

### Data & Features
1. ✅ Use 2018-2025 data only (modern F1 era)
2. ✅ BigQuery for feature engineering (scalability)
3. ✅ 183 features with exponential temporal weighting (λ=0.15)
4. ✅ Sequence-based ordering to prevent data leakage
5. ✅ Time-based train/val/test split (not random)

### Model Training
6. ✅ 3 algorithms per target (XGBoost, LightGBM, Random Forest)
7. ✅ Local training on Mac (free, identical quality to cloud)
8. ✅ Optuna hyperparameter optimization (30 trials per model)
9. ✅ GCS for model storage and versioning
10. ⏳ Ensemble models for final predictions

### API & Deployment
11. ⏳ Two-tier prediction system (pre/post qualifying)
12. ✅ Weather scenarios in V1 (not V2) - user requested
13. ⏳ FastAPI + Google Cloud Run deployment
14. ⏳ Redis caching for feature computation
15. ⏳ API key auth + rate limiting

### Product Strategy
16. ⏳ Free tier for casual users, premium for advanced features
17. ⏳ Vercel for dashboard hosting (free tier)
18. ⏳ Real-time data integrations in V2 (not V1)
19. ⏳ Focus on transparency (confidence scores, explanations)
20. ⏳ Progressive accuracy (predictions improve with more data)

---

## 📈 SUCCESS METRICS TO TRACK

### Model Performance
- Position MAE < 3.0 ✅ (achieved: 1.72)
- Podium F1 > 0.65 ⏳
- Points F1 > 0.70 ⏳
- Fastest Lap Precision > 0.60 ⏳

### API Performance
- Response time P95 < 500ms ⏳
- Uptime > 99.5% ⏳
- Error rate < 0.1% ⏳

### User Engagement
- Daily active users
- Prediction accuracy feedback
- Feature usage statistics
- API request volume

### Business Metrics
- User retention (7-day, 28-day)
- Premium conversion rate
- Cost per prediction
- Revenue (if monetized)

---

## 🎯 IMMEDIATE NEXT ACTIONS

**This Week (Complete Module 4):**
1. **Create 7 ensemble models** (~2 hours)
   - Combine XGBoost + LightGBM + Random Forest
   - Optimize weights on validation set
   - Upload to GCS

2. **Test set evaluation** (~1 hour)
   - Run all 28 models on held-out test set
   - Generate final accuracy metrics
   - Error analysis and documentation

3. **Model registry** (~30 minutes)
   - Create model_versions.json
   - Document recommended model for each prediction
   - Save to GCS

**Next Week (Start Module 5):**
4. **Set up FastAPI project structure**
   - Initialize repository
   - Create API scaffolding
   - Set up local development environment

5. **Implement core prediction endpoints**
   - Two-tier prediction system
   - Weather scenario support
   - Model loading and inference

**Following Weeks:**
6. Deploy API to Cloud Run
7. Build dashboard with Next.js
8. Testing and launch

---

## 📝 NOTES & CONSIDERATIONS

### Technical Debt
- No A/B testing framework yet (add in V2)
- No model monitoring/alerting yet (add post-launch)
- No automated retraining pipeline (add in V2)
- Feature store not implemented (could improve latency)

### Known Limitations
- Predictions don't account for:
  - Mid-season driver changes (Ricciardo to Alpine, etc.)
  - Major regulation changes mid-season
  - Circuit layout modifications
  - Unexpected technical directives
- Weather forec
---

## 🔍 IMPORTANT: TWO-TIER EVALUATION STRUCTURE

Your project uses a **three-way split** with two separate evaluation sets:

### Split Structure
```
Total: 167 races, 3,338 examples
│
├─ Test Set: 2 races, 40 examples (HELD OUT)
│  └─ 2023 Bahrain R1, 2024 Chinese R5
│
└─ Remaining: 165 races, 3,298 examples
   │
   ├─ Train: 131 races, 2,638 examples (80%)
   │  └─ Used for model training with sample weights
   │
   └─ Validation: 33 races, 660 examples (20%)
      └─ Used for hyperparameter tuning (Optuna)
```

### Why Two Evaluation Sets?

**Validation Set (Used During Training):**
- Guides hyperparameter optimization (Optuna picks best hyperparameters)
- Guides ensemble weight selection (optimize combination weights)
- Models "see" this indirectly through optimization process
- XGBoost position MAE on validation: **1.72** ✅

**Test Set (Never Touched):**
- Completely independent from training process
- Provides unbiased final performance estimate
- Detects if model overfit to validation set
- Used only ONCE for final evaluation in Sub-Module 4D

### Expected Results
- **Validation MAE:** 1.72 (XGBoost position) ✅ Already achieved
- **Test MAE:** Should be 1.7-2.0 (within 10-15% of validation)
- If test MAE > 2.3 → Model overfit to validation set → Investigate

This two-tier evaluation structure is **machine learning best practice** and ensures your models will perform well on truly unseen data (like future 2025 races).