-- MASTER FEATURES WITH TARGET VARIABLES
-- Adds 9 target variables to master_features table
-- Total: 183 features + 9 targets = 192 columns

DROP TABLE IF EXISTS f1_predictor.master_features_with_targets;

CREATE OR REPLACE TABLE f1_predictor.master_features_with_targets AS

WITH 
-- Get race results for targets
race_targets AS (
  SELECT
    Year,
    Round,
    Driver,
    Position as race_position,
    Status,
    CASE 
      WHEN Position IS NULL OR Status LIKE '%DNF%' OR Status LIKE '%Retired%' 
      OR Status LIKE '%Collision%' OR Status LIKE '%Accident%'
      THEN 1 
      ELSE 0 
    END as is_dnf
  FROM f1_predictor.race_results_clean
  WHERE SessionType = 'Race'
),

-- Get qualifying results
quali_targets AS (
  SELECT
    Year,
    Round,
    Driver,
    Position as quali_position
  FROM f1_predictor.race_results_clean
  WHERE SessionType = 'Qualifying'
),

-- Identify fastest lap per race from lap_times
fastest_lap_per_race AS (
  SELECT
    Year,
    Round,
    Driver,
    1 as set_fastest_lap
  FROM (
    SELECT
      Year,
      Round,
      Driver,
      LapTimeSeconds,
      MIN(LapTimeSeconds) OVER (PARTITION BY Year, Round) as race_fastest_lap
    FROM f1_predictor.lap_times_clean
    WHERE SessionType = 'Race'
      AND LapTimeSeconds IS NOT NULL
      AND LapTimeSeconds > 0
  )
  WHERE LapTimeSeconds = race_fastest_lap
  QUALIFY ROW_NUMBER() OVER (PARTITION BY Year, Round ORDER BY Driver) = 1
),

-- Get teammate and compare positions
teammate_battle AS (
  SELECT
    r1.Year,
    r1.Round,
    r1.Driver,
    r2.Driver as teammate,
    r1.Position as driver_position,
    r2.Position as teammate_position,
    CASE
        WHEN r1.Position IS NOT NULL AND r2.Position IS NOT NULL 
            AND r1.Position < r2.Position THEN 1  -- Driver beat teammate
        WHEN r1.Position IS NOT NULL AND r2.Position IS NULL THEN 1  -- Teammate DNF
        WHEN r1.Position IS NULL AND r2.Position IS NOT NULL THEN 0  -- Driver DNF
        WHEN r1.Position IS NOT NULL AND r2.Position IS NOT NULL 
            AND r1.Position > r2.Position THEN 0  -- Driver lost to teammate
        ELSE NULL  -- Both DNF or no comparison possible
    END as beat_teammate
  FROM f1_predictor.race_results_clean r1
  INNER JOIN f1_predictor.race_results_clean r2
    ON r1.Year = r2.Year
    AND r1.Round = r2.Round
    AND r1.Team = r2.Team
    AND r1.Driver != r2.Driver
    AND r1.SessionType = 'Race'
    AND r2.SessionType = 'Race'
)

SELECT
  mf.*,
  
  -- ============ TARGET VARIABLES (9) ============
  
  -- Target 1: Race position (regression, 1-20)
  rt.race_position as position,
  
  -- Target 2: Podium (classification, binary)
  CASE WHEN rt.race_position <= 3 THEN 1 ELSE 0 END as podium,
  
  -- Target 3: Points finish (classification, binary)
  CASE WHEN rt.race_position <= 10 THEN 1 ELSE 0 END as points,
  
  -- Target 4: DNF (classification, binary)
  COALESCE(rt.is_dnf, 0) as dnf,
  
  -- Target 5: Qualifying position (regression, 1-20)
  qt.quali_position,
  
  -- Target 6: Q3 appearance (classification, binary)
  CASE WHEN qt.quali_position <= 10 THEN 1 ELSE 0 END as quali_top10,
  
  -- Target 7: Fastest lap (classification, binary)
  COALESCE(fl.set_fastest_lap, 0) as fastest_lap,
  
  -- Target 8: Beat teammate (classification, binary)
  tb.beat_teammate,
  
  -- Target 9: Position change (regression, negative = lost positions)
  CASE 
    WHEN qt.quali_position IS NOT NULL AND rt.race_position IS NOT NULL 
    THEN CAST(qt.quali_position AS FLOAT64) - CAST(rt.race_position AS FLOAT64)
    ELSE NULL 
  END as position_change

FROM f1_predictor.master_features mf
LEFT JOIN race_targets rt
  ON mf.Year = rt.Year AND mf.Round = rt.Round AND mf.Driver = rt.Driver
LEFT JOIN quali_targets qt
  ON mf.Year = qt.Year AND mf.Round = qt.Round AND mf.Driver = qt.Driver
LEFT JOIN fastest_lap_per_race fl
  ON mf.Year = fl.Year AND mf.Round = fl.Round AND mf.Driver = fl.Driver
LEFT JOIN teammate_battle tb
  ON mf.Year = tb.Year AND mf.Round = tb.Round AND mf.Driver = tb.Driver

ORDER BY Year, Round, Driver;