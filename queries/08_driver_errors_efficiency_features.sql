-- Driver Errors & Efficiency Features (Features 40-42)
-- Feature 39 (track limits) removed - data not available after cleaning

DROP TABLE IF EXISTS f1_predictor.driver_errors_efficiency_features;

CREATE TABLE f1_predictor.driver_errors_efficiency_features AS

WITH race_order AS (
  SELECT DISTINCT
    Year,
    Round,
    Circuit,
    Year * 100 + Round as race_id
  FROM f1_predictor.race_results_clean
),

-- Feature 40: Q1 knockouts (from qualifying results)
qualifying_results AS (
  SELECT
    r.Year,
    r.Round,
    r.Circuit,
    r.Driver,
    r.Position as quali_position,
    r.Q1,
    r.Q2,
    r.Q3,
    ro.race_id,
    -- Q1 knockout = no Q2 time (eliminated in Q1)
    CASE 
      WHEN r.Q1 IS NOT NULL AND r.Q2 IS NULL 
      THEN 1 
      ELSE 0 
    END as knocked_out_q1
  FROM f1_predictor.race_results_clean r
  INNER JOIN race_order ro
    ON r.Year = ro.Year AND r.Round = ro.Round
  WHERE r.SessionType = 'Qualifying'
),

q1_knockout_history AS (
  SELECT
    curr.Year,
    curr.Round,
    curr.Circuit,
    curr.Driver,
    curr.race_id,
    ARRAY_AGG(
      STRUCT(
        hist.knocked_out_q1,
        hist.race_id
      )
      ORDER BY hist.race_id DESC
      LIMIT 10
    ) as quali_history
  FROM (SELECT DISTINCT Year, Round, Circuit, Driver, race_id FROM qualifying_results) curr
  LEFT JOIN qualifying_results hist
    ON hist.Driver = curr.Driver
    AND hist.race_id < curr.race_id
  GROUP BY curr.Year, curr.Round, curr.Circuit, curr.Driver, curr.race_id
),

-- Feature 41-42: Points efficiency (from race results)
race_results AS (
  SELECT
    r.Year,
    r.Round,
    r.Circuit,
    r.Driver,
    r.Position,
    r.Points,
    ro.race_id
  FROM f1_predictor.race_results_clean r
  INNER JOIN race_order ro
    ON r.Year = ro.Year AND r.Round = ro.Round
  WHERE r.SessionType = 'Race'
    AND r.Position IS NOT NULL
),

points_efficiency_history AS (
  SELECT
    curr.Year,
    curr.Round,
    curr.Circuit,
    curr.Driver,
    curr.race_id,
    ARRAY_AGG(
      STRUCT(
        hist.Points,
        hist.Position,
        hist.race_id
      )
      ORDER BY hist.race_id DESC
      LIMIT 5
    ) as race_history
  FROM (SELECT DISTINCT Year, Round, Circuit, Driver, race_id FROM race_results) curr
  LEFT JOIN race_results hist
    ON hist.Driver = curr.Driver
    AND hist.race_id < curr.race_id
  GROUP BY curr.Year, curr.Round, curr.Circuit, curr.Driver, curr.race_id
),

computed_features AS (
  SELECT
    q1h.Year,
    q1h.Round,
    q1h.Circuit,
    q1h.Driver,
    
    -- FEATURE 40: Q1 knockout rate (last 10 qualifications)
    (
      SELECT 
        SUM(h.knocked_out_q1) / NULLIF(COUNT(*), 0)
      FROM UNNEST(q1h.quali_history) h
    ) as driver_q1_knockout_rate_last_10,
    
    -- FEATURE 41: Recent points rate (points scored / max possible)
    -- Max possible = 25 per race × number of races
    (
      SELECT 
        SUM(h.Points) / (COUNT(*) * 25.0)
      FROM UNNEST(peh.race_history) h
    ) as driver_recent_points_rate,
    
    -- FEATURE 42: Points efficiency (actual points vs expected from positions)
    -- Expected points from position: P1=25, P2=18, P3=15, etc.
    (
      SELECT 
        AVG(
          h.Points / NULLIF(
            CASE 
              WHEN h.Position = 1 THEN 25.0
              WHEN h.Position = 2 THEN 18.0
              WHEN h.Position = 3 THEN 15.0
              WHEN h.Position = 4 THEN 12.0
              WHEN h.Position = 5 THEN 10.0
              WHEN h.Position = 6 THEN 8.0
              WHEN h.Position = 7 THEN 6.0
              WHEN h.Position = 8 THEN 4.0
              WHEN h.Position = 9 THEN 2.0
              WHEN h.Position = 10 THEN 1.0
              ELSE 0.01  -- Avoid divide by zero
            END, 
          0)
        )
      FROM UNNEST(peh.race_history) h
    ) as driver_points_efficiency
    
  FROM q1_knockout_history q1h
  LEFT JOIN points_efficiency_history peh
    ON q1h.Year = peh.Year
    AND q1h.Round = peh.Round
    AND q1h.Driver = peh.Driver
)

SELECT
  Year,
  Round,
  Circuit,
  Driver,
  
  -- Feature 40: Q1 knockout rate
  COALESCE(driver_q1_knockout_rate_last_10, 0.0) as driver_q1_knockout_rate_last_10,
  
  -- Feature 41: Recent points rate
  COALESCE(driver_recent_points_rate, 0.0) as driver_recent_points_rate,
  
  -- Feature 42: Points efficiency
  COALESCE(driver_points_efficiency, 1.0) as driver_points_efficiency

FROM computed_features
ORDER BY Year, Round, Driver;