-- Query 12: Race Context Features (~20-25 features)
-- Grid position, championship stakes, field competitiveness, season phase

DROP TABLE IF EXISTS `f1_predictor.race_context_features`;

CREATE TABLE `f1_predictor.race_context_features` AS

WITH race_order AS (
  SELECT DISTINCT
    Year,
    Round,
    Circuit,
    Year * 100 + Round as race_id
  FROM f1_predictor.race_results_clean
  WHERE SessionType = 'Race'
),

-- Get grid positions from race results
grid_positions AS (
  SELECT 
    r.Year,
    r.Round,
    r.Circuit,
    r.Driver,
    r.GridPosition,
    ro.race_id
  FROM f1_predictor.race_results_clean r
  INNER JOIN race_order ro
    ON r.Year = ro.Year AND r.Round = ro.Round
  WHERE r.SessionType = 'Race'
    AND r.GridPosition IS NOT NULL
),

-- Championship standings (from driver_championship_features or recalculate)
driver_points_before_race AS (
  SELECT
    curr.Year,
    curr.Round,
    curr.Circuit,
    curr.Driver,
    curr.race_id,
    COALESCE(
      (
        SELECT SUM(hist.Points)
        FROM f1_predictor.race_results_clean hist
        INNER JOIN race_order hist_ro
          ON hist.Year = hist_ro.Year AND hist.Round = hist_ro.Round
        WHERE hist.Driver = curr.Driver
          AND hist.Year = curr.Year
          AND hist.SessionType = 'Race'
          AND hist_ro.race_id < curr.race_id
          AND hist.Points IS NOT NULL
      ),
      0
    ) as points_before_race
  FROM (SELECT DISTINCT Year, Round, Circuit, Driver, race_id FROM grid_positions) curr
),

-- Championship leader points at each race
championship_leader AS (
  SELECT
    Year,
    race_id,
    MAX(points_before_race) as leader_points
  FROM driver_points_before_race
  GROUP BY Year, race_id
),

-- Driver championship position
driver_championship_rank AS (
  SELECT
    dpb.Year,
    dpb.Round,
    dpb.Circuit,
    dpb.Driver,
    dpb.race_id,
    dpb.points_before_race,
    cl.leader_points,
    (cl.leader_points - dpb.points_before_race) as points_behind_leader,
    DENSE_RANK() OVER (
      PARTITION BY dpb.Year, dpb.race_id
      ORDER BY dpb.points_before_race DESC
    ) as championship_position
  FROM driver_points_before_race dpb
  LEFT JOIN championship_leader cl
    ON dpb.Year = cl.Year
    AND dpb.race_id = cl.race_id
),

-- Field competitiveness from qualifying
qualifying_analysis AS (
  SELECT
    q.Year,
    q.Round,
    q.Circuit,
    ro.race_id,
    STDDEV(q.Position) as grid_std_dev,
    MAX(q.Position) - MIN(q.Position) as grid_range,
    -- Top 3 spread
    MAX(CASE WHEN q.Position <= 3 THEN q.Position END) - 
    MIN(CASE WHEN q.Position <= 3 THEN q.Position END) as top3_quali_spread,
    -- Top 10 spread
    MAX(CASE WHEN q.Position <= 10 THEN q.Position END) - 
    MIN(CASE WHEN q.Position <= 10 THEN q.Position END) as top10_quali_spread
  FROM f1_predictor.race_results_clean q
  INNER JOIN race_order ro
    ON q.Year = ro.Year AND q.Round = ro.Round
  WHERE q.SessionType = 'Qualifying'
    AND q.Position IS NOT NULL
  GROUP BY q.Year, q.Round, q.Circuit, ro.race_id
),

-- Season phase info
season_info AS (
  SELECT
    Year,
    Round,
    MAX(Round) OVER (PARTITION BY Year) as total_rounds_in_season,
    MAX(Round) OVER (PARTITION BY Year) - Round as races_remaining,
    Round as race_number_in_season,
    ROUND(Round / MAX(Round) OVER (PARTITION BY Year), 2) as season_progress_pct
  FROM race_order
),

-- Days since last race
race_dates AS (
  SELECT
    curr.Year,
    curr.Round,
    curr.race_id,
    COALESCE(
      DATE_DIFF(
        DATE_ADD(DATE(curr.Year, 3, 1), INTERVAL CAST(curr.Round * 14 AS INT64) DAY),
        DATE_ADD(DATE(prev.Year, 3, 1), INTERVAL CAST(prev.Round * 14 AS INT64) DAY),
        DAY
      ),
      14
    ) as days_since_last_race
  FROM race_order curr
  LEFT JOIN race_order prev
    ON curr.Year = prev.Year
    AND curr.Round = prev.Round + 1
),

-- Expected race strategy (from circuit characteristics)
circuit_strategy AS (
  SELECT
    Circuit,
    -- Expected pit stops based on circuit tire deg
    CASE
      WHEN Circuit LIKE '%Monaco%' 
        OR Circuit LIKE '%Hungary%' 
        OR Circuit LIKE '%Singapore%' THEN 1.2
      WHEN Circuit LIKE '%Silverstone%' 
        OR Circuit LIKE '%Bahrain%' 
        OR Circuit LIKE '%Suzuka%' THEN 2.0
      ELSE 1.5
    END as expected_pit_stops
  FROM (SELECT DISTINCT Circuit FROM f1_predictor.race_results_clean WHERE SessionType = 'Race')
),

computed_features AS (
  SELECT
    gp.Year,
    gp.Round,
    gp.Circuit,
    gp.Driver,
    gp.race_id,
    
    -- Grid position features
    gp.GridPosition,
    gp.GridPosition / 20.0 as grid_position_normalized,
    
    -- Grid vs championship position gap
    gp.GridPosition - dcr.championship_position as grid_vs_championship_gap,
    
    -- Championship context
    dcr.points_before_race,
    dcr.championship_position,
    dcr.points_behind_leader,
    
    -- Max points remaining in season
    si.races_remaining * 26 as max_points_remaining,
    
    -- Championship stakes (1=low, 2=medium, 3=high)
    CASE
      WHEN dcr.points_behind_leader <= 25 THEN 3
      WHEN dcr.points_behind_leader <= 50 THEN 2
      ELSE 1
    END as championship_stakes_level,
    
    -- Field competitiveness
    qa.grid_std_dev,
    qa.top3_quali_spread,
    qa.top10_quali_spread,
    
    -- Predictability (inverse of variance)
    1.0 / NULLIF(qa.grid_std_dev, 0) as field_predictability_score,
    
    -- Season phase
    si.race_number_in_season,
    si.races_remaining,
    si.season_progress_pct,
    
    -- Time context
    rd.days_since_last_race,
    
    -- Race timing category
    CASE
      WHEN rd.days_since_last_race <= 7 THEN 1  -- Back-to-back
      WHEN rd.days_since_last_race <= 14 THEN 2  -- Standard
      ELSE 3  -- Extended break
    END as race_timing_category,
    
    -- Expected strategy
    cs.expected_pit_stops,
    
    -- Expected race chaos score
    qa.grid_std_dev * 0.3 as expected_race_chaos_score
    
  FROM grid_positions gp
  LEFT JOIN driver_championship_rank dcr
    ON gp.Year = dcr.Year
    AND gp.Round = dcr.Round
    AND gp.Driver = dcr.Driver
  LEFT JOIN qualifying_analysis qa
    ON gp.Year = qa.Year
    AND gp.Round = qa.Round
  LEFT JOIN season_info si
    ON gp.Year = si.Year
    AND gp.Round = si.Round
  LEFT JOIN race_dates rd
    ON gp.Year = rd.Year
    AND gp.Round = rd.Round
  LEFT JOIN circuit_strategy cs
    ON gp.Circuit = cs.Circuit
)

SELECT
  Year,
  Round,
  Circuit,
  Driver,
  
  -- Grid position features
  COALESCE(GridPosition, 20) as grid_position,
  COALESCE(grid_position_normalized, 1.0) as grid_position_normalized,
  COALESCE(grid_vs_championship_gap, 0) as grid_vs_championship_gap,
  
  -- Championship context
  COALESCE(points_before_race, 0.0) as driver_points_before_race,
  COALESCE(championship_position, 20) as driver_championship_position_before_race,
  COALESCE(points_behind_leader, 500.0) as driver_points_behind_leader_before_race,
  COALESCE(max_points_remaining, 260.0) as max_points_remaining_in_season,
  COALESCE(championship_stakes_level, 1) as championship_stakes_level,
  
  -- Field competitiveness
  COALESCE(grid_std_dev, 5.0) as field_grid_std_dev,
  COALESCE(top3_quali_spread, 0.5) as top3_qualifying_spread,
  COALESCE(top10_quali_spread, 5.0) as top10_qualifying_spread,
  COALESCE(field_predictability_score, 0.2) as field_predictability_score,
  
  -- Season phase
  COALESCE(race_number_in_season, 10) as race_number_in_season,
  COALESCE(races_remaining, 10) as races_remaining_in_season,
  COALESCE(season_progress_pct, 0.5) as season_progress_percentage,
  
  -- Time context
  COALESCE(days_since_last_race, 14) as days_since_last_race,
  COALESCE(race_timing_category, 2) as race_timing_category,
  
  -- Strategy
  COALESCE(expected_pit_stops, 1.5) as circuit_expected_pit_stops_context,
  
  -- Race chaos
  COALESCE(expected_race_chaos_score, 1.5) as expected_race_chaos_score

FROM computed_features

ORDER BY Year, Round, Driver;