-- Query 16: Advanced Tire Strategy Features
-- Adds 4 features: starting compound, tire age at start, optimal pit window, tire management score

CREATE OR REPLACE TABLE f1_predictor.advanced_tire_strategy_features AS

WITH race_order AS (
  SELECT DISTINCT
    Year,
    Round,
    ROW_NUMBER() OVER (ORDER BY Year, Round) as race_sequence
  FROM f1_predictor.race_results_clean
  WHERE SessionType = 'Race'
),

-- Starting tire compound (first lap of race)
starting_compound AS (
  SELECT
    Year,
    Round,
    Driver,
    FIRST_VALUE(Compound) OVER (
      PARTITION BY Year, Round, Driver 
      ORDER BY LapNumber
    ) as start_compound
  FROM f1_predictor.lap_times_clean
  WHERE SessionType = 'Race'
    AND Compound IS NOT NULL
    AND LapNumber >= 1
  QUALIFY ROW_NUMBER() OVER (PARTITION BY Year, Round, Driver ORDER BY LapNumber) = 1
),

-- Tire age at race start (Q2 rule: top 10 must use Q2 tires)
-- If qualified in top 10, estimate 2-3 laps of tire age
starting_tire_age AS (
  SELECT
    rr.Year,
    rr.Round,
    rr.Driver,
    CASE
      WHEN rr.GridPosition <= 10 THEN 2.5  -- Top 10: used Q2 tires (~2-3 laps old)
      ELSE 0.0  -- Outside top 10: fresh tires
    END as tire_age_estimate
  FROM f1_predictor.race_results_clean rr
  WHERE rr.SessionType = 'Race'
    AND rr.GridPosition IS NOT NULL
),

-- Optimal pit window (when tire degradation becomes significant)
-- Based on when lap times start increasing consistently
optimal_pit_timing AS (
  SELECT
    Year,
    Round,
    Circuit,
    Driver,
    -- Average tire life where degradation becomes problematic (20+ laps)
    AVG(
      CASE 
        WHEN TyreLife >= 15 THEN TyreLife 
        ELSE NULL 
      END
    ) as estimated_optimal_pit_lap
  FROM f1_predictor.lap_times_clean
  WHERE SessionType = 'Race'
    AND TyreLife IS NOT NULL
    AND Compound IS NOT NULL
  GROUP BY Year, Round, Circuit, Driver
),

-- Driver tire management score (driver vs field average)
driver_tire_management AS (
  SELECT
    dtl.Year,
    dtl.Round,
    dtl.Driver,
    
    -- Driver's average tire life
    AVG(dtl.max_tire_life) as driver_avg_tire_life,
    
    -- Field average for comparison
    AVG(AVG(dtl.max_tire_life)) OVER (PARTITION BY dtl.Year, dtl.Round) as field_avg_tire_life
    
  FROM (
    SELECT
      Year,
      Round,
      Driver,
      Compound,
      MAX(TyreLife) as max_tire_life
    FROM f1_predictor.lap_times_clean
    WHERE SessionType = 'Race'
      AND TyreLife IS NOT NULL
      AND Compound IS NOT NULL
    GROUP BY Year, Round, Driver, Compound
  ) dtl
  GROUP BY dtl.Year, dtl.Round, dtl.Driver
)

SELECT
  rr.Year,
  rr.Round,
  rr.Driver,
  
  -- Feature 1: Starting tire compound
  COALESCE(sc.start_compound, 'MEDIUM') as starting_tire_compound,
  
  -- Feature 2: Tire age at race start (laps)
  COALESCE(sta.tire_age_estimate, 0.0) as tire_age_at_race_start,
  
  -- Feature 3: Optimal pit window lap (estimated)
  COALESCE(opt.estimated_optimal_pit_lap, 25.0) as optimal_pit_window_lap,
  
  -- Feature 4: Driver tire management score (>1.0 = better than field)
  COALESCE(
    dtm.driver_avg_tire_life / NULLIF(dtm.field_avg_tire_life, 0),
    1.0
  ) as driver_tire_management_score

FROM f1_predictor.race_results_clean rr
INNER JOIN race_order ro
  ON rr.Year = ro.Year AND rr.Round = ro.Round
LEFT JOIN starting_compound sc
  ON rr.Year = sc.Year AND rr.Round = sc.Round AND rr.Driver = sc.Driver
LEFT JOIN starting_tire_age sta
  ON rr.Year = sta.Year AND rr.Round = sta.Round AND rr.Driver = sta.Driver
LEFT JOIN optimal_pit_timing opt
  ON rr.Year = opt.Year AND rr.Round = opt.Round AND rr.Driver = opt.Driver
LEFT JOIN driver_tire_management dtm
  ON rr.Year = dtm.Year AND rr.Round = dtm.Round AND rr.Driver = dtm.Driver

WHERE rr.SessionType = 'Race'

-- Deduplicate: one row per driver per race
QUALIFY ROW_NUMBER() OVER (PARTITION BY rr.Year, rr.Round, rr.Driver ORDER BY rr.Team) = 1

ORDER BY Year, Round, Driver;