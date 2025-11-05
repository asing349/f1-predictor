-- ADD TARGET VARIABLES & TRAIN/TEST SPLIT TO MASTER FEATURES
-- Creates 9 target columns + 1 split column

CREATE OR REPLACE TABLE f1_predictor.master_features_with_targets AS

WITH 

-- Get race results (finishing positions)
race_results AS (
  SELECT
    Year,
    Round,
    Driver,
    Position as finish_position,
    GridPosition as grid_position,
    Status,
    Points as points_scored
  FROM f1_predictor.race_results_clean
  WHERE SessionType = 'Race'
),

-- Get qualifying results
quali_results AS (
  SELECT
    Year,
    Round,
    Driver,
    Position as quali_position
  FROM f1_predictor.race_results_clean
  WHERE SessionType = 'Qualifying'
),

-- Identify fastest lap setter per race
fastest_lap_setter AS (
  SELECT
    Year,
    Round,
    Driver,
    1 as set_fastest_lap
  FROM f1_predictor.lap_times_clean
  WHERE SessionType = 'Race'
    AND LapTimeSeconds IS NOT NULL
    AND LapTimeSeconds > 0
  GROUP BY Year, Round, Driver
  QUALIFY ROW_NUMBER() OVER (PARTITION BY Year, Round ORDER BY MIN(LapTimeSeconds)) = 1
),

-- Teammate comparison (who finished ahead)
teammate_comparison AS (
  SELECT
    rr1.Year,
    rr1.Round,
    rr1.Driver,
    CASE
      WHEN rr1.Position < rr2.Position THEN 1
      WHEN rr1.Position IS NOT NULL AND rr2.Position IS NULL THEN 1  -- Teammate DNF
      ELSE 0
    END as beat_teammate
  FROM f1_predictor.race_results_clean rr1
  INNER JOIN f1_predictor.race_results_clean rr2
    ON rr1.Year = rr2.Year
    AND rr1.Round = rr2.Round
    AND rr1.Team = rr2.Team
    AND rr1.Driver != rr2.Driver
    AND rr1.SessionType = 'Race'
    AND rr2.SessionType = 'Race'
)

SELECT
  mf.*,
  
  -- ============ TARGET 1: Race Position (Regression) ============
  rr.finish_position as position,
  
  -- ============ TARGET 2: Podium (Classification) ============
  CASE WHEN rr.finish_position <= 3 THEN 1 ELSE 0 END as podium,
  
  -- ============ TARGET 3: Points (Classification) ============
  CASE WHEN rr.finish_position <= 10 THEN 1 ELSE 0 END as points,
  
  -- ============ TARGET 4: DNF (Classification) ============
  CASE 
    WHEN rr.Status NOT IN ('Finished', '+1 Lap', '+2 Laps', '+3 Laps', '+4 Laps', '+5 Laps') 
    THEN 1 
    ELSE 0 
  END as dnf,
  
  -- ============ TARGET 5: Qualifying Position (Regression) ============
  qr.quali_position,
  
  -- ============ TARGET 6: Qualified Top 10 (Classification) ============
  CASE WHEN qr.quali_position <= 10 THEN 1 ELSE 0 END as quali_top10,
  
  -- ============ TARGET 7: Set Fastest Lap (Classification) ============
  COALESCE(fls.set_fastest_lap, 0) as fastest_lap,
  
  -- ============ TARGET 8: Beat Teammate (Classification) ============
  COALESCE(tc.beat_teammate, 0) as beat_teammate,
  
  -- ============ TARGET 9: Position Change (Regression) ============
  rr.finish_position - rr.grid_position as position_change,
  
  -- ============ TRAIN/TEST SPLIT ============
  COALESCE(tts.split, 'TRAIN') as split

FROM f1_predictor.master_features mf

-- Join race results for position
LEFT JOIN race_results rr
  ON mf.Year = rr.Year AND mf.Round = rr.Round AND mf.Driver = rr.Driver

-- Join qualifying results
LEFT JOIN quali_results qr
  ON mf.Year = qr.Year AND mf.Round = qr.Round AND mf.Driver = qr.Driver

-- Join fastest lap setter
LEFT JOIN fastest_lap_setter fls
  ON mf.Year = fls.Year AND mf.Round = fls.Round AND mf.Driver = fls.Driver

-- Join teammate comparison
LEFT JOIN teammate_comparison tc
  ON mf.Year = tc.Year AND mf.Round = tc.Round AND mf.Driver = tc.Driver

-- Join train/test split
LEFT JOIN f1_predictor.train_test_split tts
  ON mf.Year = tts.Year AND mf.Round = tts.Round

ORDER BY Year, Round, Driver;