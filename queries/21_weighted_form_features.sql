-- Query 21: Exponentially Weighted Form Features (FIXED - CORRECT WINDOWS)
-- Uses proper window functions without duplicates
-- CRITICAL: Only uses races BEFORE current round (no data leakage)

DROP TABLE IF EXISTS f1_predictor.weighted_form_features;

CREATE OR REPLACE TABLE f1_predictor.weighted_form_features AS

WITH race_sequences AS (
  -- One sequence number per round (globally)
  SELECT
    Year,
    Round,
    ROW_NUMBER() OVER (ORDER BY Year, Round) as race_seq
  FROM (
    SELECT DISTINCT Year, Round
    FROM f1_predictor.race_results_clean
    WHERE SessionType = 'Race'
  )
),

driver_race_data AS (
  -- ONE row per driver per race with all needed data
  SELECT DISTINCT
    rr.Year,
    rr.Round,
    rr.Driver,
    rr.Team,
    rs.race_seq,
    rr.Position as race_pos,
    rr.Points as race_pts,
    quali.Position as quali_pos
  FROM f1_predictor.race_results_clean rr
  INNER JOIN race_sequences rs
    ON rr.Year = rs.Year AND rr.Round = rs.Round
  LEFT JOIN f1_predictor.race_results_clean quali
    ON rr.Year = quali.Year
    AND rr.Round = quali.Round
    AND rr.Driver = quali.Driver
    AND quali.SessionType = 'Qualifying'
  WHERE rr.SessionType = 'Race'
),

driver_with_windows AS (
  -- Apply window functions to get prior race arrays
  SELECT
    Year,
    Round,
    Driver,
    Team,
    race_seq,
    
    -- Last 10 race positions for this driver
    ARRAY_AGG(race_pos) OVER (
      PARTITION BY Driver
      ORDER BY race_seq
      ROWS BETWEEN 10 PRECEDING AND 1 PRECEDING
    ) as prev_positions,
    
    -- Last 10 race points for this driver
    ARRAY_AGG(race_pts) OVER (
      PARTITION BY Driver
      ORDER BY race_seq
      ROWS BETWEEN 10 PRECEDING AND 1 PRECEDING
    ) as prev_points,
    
    -- Last 10 quali positions for this driver
    ARRAY_AGG(quali_pos) OVER (
      PARTITION BY Driver
      ORDER BY race_seq
      ROWS BETWEEN 10 PRECEDING AND 1 PRECEDING
    ) as prev_quali,
    
    -- Last 10 race sequences (for calculating weights)
    ARRAY_AGG(race_seq) OVER (
      PARTITION BY Driver
      ORDER BY race_seq
      ROWS BETWEEN 10 PRECEDING AND 1 PRECEDING
    ) as prev_sequences
    
  FROM driver_race_data
),

driver_weighted_calcs AS (
  SELECT
    Year,
    Round,
    Driver,
    Team,
    race_seq,
    
    -- Weighted avg position last 3
    (SELECT SUM(pos * EXP(-0.15 * (race_seq - seq))) / NULLIF(SUM(EXP(-0.15 * (race_seq - seq))), 0)
     FROM UNNEST(prev_positions) as pos WITH OFFSET
     JOIN UNNEST(prev_sequences) as seq WITH OFFSET USING(OFFSET)
     WHERE pos IS NOT NULL AND race_seq - seq BETWEEN 1 AND 3
    ) as driver_weighted_avg_position_last_3,
    
    -- Weighted avg position last 5
    (SELECT SUM(pos * EXP(-0.15 * (race_seq - seq))) / NULLIF(SUM(EXP(-0.15 * (race_seq - seq))), 0)
     FROM UNNEST(prev_positions) as pos WITH OFFSET
     JOIN UNNEST(prev_sequences) as seq WITH OFFSET USING(OFFSET)
     WHERE pos IS NOT NULL AND race_seq - seq BETWEEN 1 AND 5
    ) as driver_weighted_avg_position_last_5,
    
    -- Weighted avg position last 10
    (SELECT SUM(pos * EXP(-0.15 * (race_seq - seq))) / NULLIF(SUM(EXP(-0.15 * (race_seq - seq))), 0)
     FROM UNNEST(prev_positions) as pos WITH OFFSET
     JOIN UNNEST(prev_sequences) as seq WITH OFFSET USING(OFFSET)
     WHERE pos IS NOT NULL AND race_seq - seq BETWEEN 1 AND 10
    ) as driver_weighted_avg_position_last_10,
    
    -- Weighted points last 3
    (SELECT SUM(pts * EXP(-0.15 * (race_seq - seq))) / NULLIF(SUM(EXP(-0.15 * (race_seq - seq))), 0)
     FROM UNNEST(prev_points) as pts WITH OFFSET
     JOIN UNNEST(prev_sequences) as seq WITH OFFSET USING(OFFSET)
     WHERE pts IS NOT NULL AND race_seq - seq BETWEEN 1 AND 3
    ) as driver_weighted_points_last_3,
    
    -- Weighted points last 5
    (SELECT SUM(pts * EXP(-0.15 * (race_seq - seq))) / NULLIF(SUM(EXP(-0.15 * (race_seq - seq))), 0)
     FROM UNNEST(prev_points) as pts WITH OFFSET
     JOIN UNNEST(prev_sequences) as seq WITH OFFSET USING(OFFSET)
     WHERE pts IS NOT NULL AND race_seq - seq BETWEEN 1 AND 5
    ) as driver_weighted_points_last_5,
    
    -- Weighted points last 10
    (SELECT SUM(pts * EXP(-0.15 * (race_seq - seq))) / NULLIF(SUM(EXP(-0.15 * (race_seq - seq))), 0)
     FROM UNNEST(prev_points) as pts WITH OFFSET
     JOIN UNNEST(prev_sequences) as seq WITH OFFSET USING(OFFSET)
     WHERE pts IS NOT NULL AND race_seq - seq BETWEEN 1 AND 10
    ) as driver_weighted_points_last_10,
    
    -- Weighted quali last 3
    (SELECT SUM(pos * EXP(-0.15 * (race_seq - seq))) / NULLIF(SUM(EXP(-0.15 * (race_seq - seq))), 0)
     FROM UNNEST(prev_quali) as pos WITH OFFSET
     JOIN UNNEST(prev_sequences) as seq WITH OFFSET USING(OFFSET)
     WHERE pos IS NOT NULL AND race_seq - seq BETWEEN 1 AND 3
    ) as driver_weighted_quali_last_3,
    
    -- Weighted quali last 5
    (SELECT SUM(pos * EXP(-0.15 * (race_seq - seq))) / NULLIF(SUM(EXP(-0.15 * (race_seq - seq))), 0)
     FROM UNNEST(prev_quali) as pos WITH OFFSET
     JOIN UNNEST(prev_sequences) as seq WITH OFFSET USING(OFFSET)
     WHERE pos IS NOT NULL AND race_seq - seq BETWEEN 1 AND 5
    ) as driver_weighted_quali_last_5,
    
    -- Weighted quali last 10
    (SELECT SUM(pos * EXP(-0.15 * (race_seq - seq))) / NULLIF(SUM(EXP(-0.15 * (race_seq - seq))), 0)
     FROM UNNEST(prev_quali) as pos WITH OFFSET
     JOIN UNNEST(prev_sequences) as seq WITH OFFSET USING(OFFSET)
     WHERE pos IS NOT NULL AND race_seq - seq BETWEEN 1 AND 10
    ) as driver_weighted_quali_last_10,
    
    -- Weighted podiums last 10
    COALESCE((SELECT SUM(EXP(-0.15 * (race_seq - seq)))
     FROM UNNEST(prev_positions) as pos WITH OFFSET
     JOIN UNNEST(prev_sequences) as seq WITH OFFSET USING(OFFSET)
     WHERE pos IS NOT NULL AND pos <= 3 AND race_seq - seq BETWEEN 1 AND 10
    ), 0) as driver_weighted_podiums_last_10,
    
    -- Weighted wins last 10
    COALESCE((SELECT SUM(EXP(-0.15 * (race_seq - seq)))
     FROM UNNEST(prev_positions) as pos WITH OFFSET
     JOIN UNNEST(prev_sequences) as seq WITH OFFSET USING(OFFSET)
     WHERE pos IS NOT NULL AND pos = 1 AND race_seq - seq BETWEEN 1 AND 10
    ), 0) as driver_weighted_wins_last_10
    
  FROM driver_with_windows
),

-- Team windows (same approach)
team_race_data AS (
  SELECT
    rr.Year,
    rr.Round,
    rr.Team,
    rs.race_seq,
    rr.Position as race_pos,
    rr.Points as race_pts
  FROM f1_predictor.race_results_clean rr
  INNER JOIN race_sequences rs
    ON rr.Year = rs.Year AND rr.Round = rs.Round
  WHERE rr.SessionType = 'Race'
),

team_with_windows AS (
  SELECT
    Year,
    Round,
    Team,
    race_seq,
    
    ARRAY_AGG(race_pos) OVER (
      PARTITION BY Team
      ORDER BY race_seq
      ROWS BETWEEN 10 PRECEDING AND 1 PRECEDING
    ) as prev_positions,
    
    ARRAY_AGG(race_pts) OVER (
      PARTITION BY Team
      ORDER BY race_seq
      ROWS BETWEEN 10 PRECEDING AND 1 PRECEDING
    ) as prev_points,
    
    ARRAY_AGG(race_seq) OVER (
      PARTITION BY Team
      ORDER BY race_seq
      ROWS BETWEEN 10 PRECEDING AND 1 PRECEDING
    ) as prev_sequences
    
  FROM team_race_data
),

team_weighted_calcs AS (
  SELECT
    Year,
    Round,
    Team,
    race_seq,
    
    -- Weighted team avg position last 5
    (SELECT SUM(pos * EXP(-0.15 * (race_seq - seq))) / NULLIF(SUM(EXP(-0.15 * (race_seq - seq))), 0)
     FROM UNNEST(prev_positions) as pos WITH OFFSET
     JOIN UNNEST(prev_sequences) as seq WITH OFFSET USING(OFFSET)
     WHERE pos IS NOT NULL AND race_seq - seq BETWEEN 1 AND 5
    ) as team_weighted_avg_position_last_5,
    
    -- Weighted team avg position last 10
    (SELECT SUM(pos * EXP(-0.15 * (race_seq - seq))) / NULLIF(SUM(EXP(-0.15 * (race_seq - seq))), 0)
     FROM UNNEST(prev_positions) as pos WITH OFFSET
     JOIN UNNEST(prev_sequences) as seq WITH OFFSET USING(OFFSET)
     WHERE pos IS NOT NULL AND race_seq - seq BETWEEN 1 AND 10
    ) as team_weighted_avg_position_last_10,
    
    -- Weighted team points last 5
    (SELECT SUM(pts * EXP(-0.15 * (race_seq - seq))) / NULLIF(SUM(EXP(-0.15 * (race_seq - seq))), 0)
     FROM UNNEST(prev_points) as pts WITH OFFSET
     JOIN UNNEST(prev_sequences) as seq WITH OFFSET USING(OFFSET)
     WHERE pts IS NOT NULL AND race_seq - seq BETWEEN 1 AND 5
    ) as team_weighted_points_last_5,
    
    -- Weighted team points last 10
    (SELECT SUM(pts * EXP(-0.15 * (race_seq - seq))) / NULLIF(SUM(EXP(-0.15 * (race_seq - seq))), 0)
     FROM UNNEST(prev_points) as pts WITH OFFSET
     JOIN UNNEST(prev_sequences) as seq WITH OFFSET USING(OFFSET)
     WHERE pts IS NOT NULL AND race_seq - seq BETWEEN 1 AND 10
    ) as team_weighted_points_last_10
    
  FROM team_with_windows
)

-- Final assembly
SELECT
  drd.Year,
  drd.Round,
  drd.Driver,
  
  -- Driver weighted form features (6)
  COALESCE(dwc.driver_weighted_avg_position_last_3, 10.0) as driver_weighted_avg_position_last_3,
  COALESCE(dwc.driver_weighted_avg_position_last_5, 10.0) as driver_weighted_avg_position_last_5,
  COALESCE(dwc.driver_weighted_avg_position_last_10, 10.0) as driver_weighted_avg_position_last_10,
  COALESCE(dwc.driver_weighted_points_last_3, 0.0) as driver_weighted_points_last_3,
  COALESCE(dwc.driver_weighted_points_last_5, 0.0) as driver_weighted_points_last_5,
  COALESCE(dwc.driver_weighted_points_last_10, 0.0) as driver_weighted_points_last_10,
  
  -- Driver weighted quali features (3)
  COALESCE(dwc.driver_weighted_quali_last_3, 10.0) as driver_weighted_quali_last_3,
  COALESCE(dwc.driver_weighted_quali_last_5, 10.0) as driver_weighted_quali_last_5,
  COALESCE(dwc.driver_weighted_quali_last_10, 10.0) as driver_weighted_quali_last_10,
  
  -- Team weighted form features (4)
  COALESCE(twc.team_weighted_avg_position_last_5, 10.0) as team_weighted_avg_position_last_5,
  COALESCE(twc.team_weighted_avg_position_last_10, 10.0) as team_weighted_avg_position_last_10,
  COALESCE(twc.team_weighted_points_last_5, 0.0) as team_weighted_points_last_5,
  COALESCE(twc.team_weighted_points_last_10, 0.0) as team_weighted_points_last_10,
  
  -- Driver weighted momentum features (2)
  dwc.driver_weighted_podiums_last_10,
  dwc.driver_weighted_wins_last_10

FROM driver_race_data drd
LEFT JOIN driver_weighted_calcs dwc
  ON drd.Year = dwc.Year AND drd.Round = dwc.Round AND drd.Driver = dwc.Driver
LEFT JOIN team_weighted_calcs twc
  ON drd.Year = twc.Year AND drd.Round = twc.Round AND drd.Team = twc.Team

-- Deduplicate (safety check)
QUALIFY ROW_NUMBER() OVER (PARTITION BY drd.Year, drd.Round, drd.Driver ORDER BY drd.Team) = 1

ORDER BY Year, Round, Driver;