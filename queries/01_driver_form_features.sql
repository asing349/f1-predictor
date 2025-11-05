-- Driver Form Features (Features 1-9)
-- Properly separates Race vs Qualifying data
-- Uses exponential decay weighting (lambda = 0.15)

DROP TABLE IF EXISTS f1_predictor.driver_form_features;

CREATE TABLE f1_predictor.driver_form_features AS

WITH race_order AS (
  SELECT DISTINCT
    Year,
    Round,
    Circuit,
    Year * 100 + Round as race_id
  FROM f1_predictor.race_results_clean
),

race_finishes AS (
  SELECT 
    r.Year,
    r.Round,
    r.Circuit,
    r.Driver,
    r.Position as race_position,
    r.Points,
    ro.race_id
  FROM f1_predictor.race_results_clean r
  INNER JOIN race_order ro
    ON r.Year = ro.Year AND r.Round = ro.Round
  WHERE r.SessionType = 'Race'
    AND r.Position IS NOT NULL
),

qualifying_positions AS (
  SELECT 
    r.Year,
    r.Round,
    r.Circuit,
    r.Driver,
    r.Position as quali_position,
    ro.race_id
  FROM f1_predictor.race_results_clean r
  INNER JOIN race_order ro
    ON r.Year = ro.Year AND r.Round = ro.Round
  WHERE r.SessionType = 'Qualifying'
    AND r.Position IS NOT NULL
),

driver_history AS (
  -- Pre-compute historical races for each driver
  SELECT
    curr.Year,
    curr.Round,
    curr.Circuit,
    curr.Driver,
    curr.race_id,
    ARRAY_AGG(
      STRUCT(
        hist.race_position,
        hist.Points,
        hist.race_id
      )
      ORDER BY hist.race_id DESC
      LIMIT 10
    ) as race_history
  FROM (SELECT DISTINCT Year, Round, Circuit, Driver, race_id FROM race_finishes) curr
  LEFT JOIN race_finishes hist
    ON hist.Driver = curr.Driver
    AND hist.race_id < curr.race_id
  GROUP BY curr.Year, curr.Round, curr.Circuit, curr.Driver, curr.race_id
),

quali_history AS (
  -- Pre-compute qualifying history
  SELECT
    curr.Year,
    curr.Round,
    curr.Circuit,
    curr.Driver,
    curr.race_id,
    ARRAY_AGG(
      STRUCT(
        hist.quali_position,
        hist.race_id
      )
      ORDER BY hist.race_id DESC
      LIMIT 10
    ) as quali_history
  FROM (SELECT DISTINCT Year, Round, Circuit, Driver, race_id FROM race_finishes) curr
  LEFT JOIN qualifying_positions hist
    ON hist.Driver = curr.Driver
    AND hist.race_id < curr.race_id
  GROUP BY curr.Year, curr.Round, curr.Circuit, curr.Driver, curr.race_id
),

computed_features AS (
  SELECT
    dh.Year,
    dh.Round,
    dh.Circuit,
    dh.Driver,
    
    -- Feature 1-3: Weighted race positions (last 3, 5, 10)
    (
      SELECT 
        SUM(h.race_position * EXP(-0.15 * (dh.race_id - h.race_id) / 10.0)) / 
        NULLIF(SUM(EXP(-0.15 * (dh.race_id - h.race_id) / 10.0)), 0)
      FROM UNNEST(ARRAY(SELECT h FROM UNNEST(dh.race_history) h LIMIT 3)) h
    ) as driver_avg_position_last_3,
    
    (
      SELECT 
        SUM(h.race_position * EXP(-0.15 * (dh.race_id - h.race_id) / 10.0)) / 
        NULLIF(SUM(EXP(-0.15 * (dh.race_id - h.race_id) / 10.0)), 0)
      FROM UNNEST(ARRAY(SELECT h FROM UNNEST(dh.race_history) h LIMIT 5)) h
    ) as driver_avg_position_last_5,
    
    (
      SELECT 
        SUM(h.race_position * EXP(-0.15 * (dh.race_id - h.race_id) / 10.0)) / 
        NULLIF(SUM(EXP(-0.15 * (dh.race_id - h.race_id) / 10.0)), 0)
      FROM UNNEST(dh.race_history) h
    ) as driver_avg_position_last_10,
    
    -- Feature 4-6: Weighted points (last 3, 5, 10)
    (
      SELECT 
        SUM(h.Points * EXP(-0.15 * (dh.race_id - h.race_id) / 10.0))
      FROM UNNEST(ARRAY(SELECT h FROM UNNEST(dh.race_history) h LIMIT 3)) h
    ) as driver_points_last_3,
    
    (
      SELECT 
        SUM(h.Points * EXP(-0.15 * (dh.race_id - h.race_id) / 10.0))
      FROM UNNEST(ARRAY(SELECT h FROM UNNEST(dh.race_history) h LIMIT 5)) h
    ) as driver_points_last_5,
    
    (
      SELECT 
        SUM(h.Points * EXP(-0.15 * (dh.race_id - h.race_id) / 10.0))
      FROM UNNEST(dh.race_history) h
    ) as driver_points_last_10,
    
    -- Feature 7-9: Weighted quali positions (last 3, 5, 10)
    (
      SELECT 
        SUM(q.quali_position * EXP(-0.15 * (dh.race_id - q.race_id) / 10.0)) / 
        NULLIF(SUM(EXP(-0.15 * (dh.race_id - q.race_id) / 10.0)), 0)
      FROM UNNEST(ARRAY(SELECT q FROM UNNEST(qh.quali_history) q LIMIT 3)) q
    ) as driver_quali_avg_last_3,
    
    (
      SELECT 
        SUM(q.quali_position * EXP(-0.15 * (dh.race_id - q.race_id) / 10.0)) / 
        NULLIF(SUM(EXP(-0.15 * (dh.race_id - q.race_id) / 10.0)), 0)
      FROM UNNEST(ARRAY(SELECT q FROM UNNEST(qh.quali_history) q LIMIT 5)) q
    ) as driver_quali_avg_last_5,
    
    (
      SELECT 
        SUM(q.quali_position * EXP(-0.15 * (dh.race_id - q.race_id) / 10.0)) / 
        NULLIF(SUM(EXP(-0.15 * (dh.race_id - q.race_id) / 10.0)), 0)
      FROM UNNEST(qh.quali_history) q
    ) as driver_quali_avg_last_10
    
  FROM driver_history dh
  LEFT JOIN quali_history qh
    ON dh.Year = qh.Year
    AND dh.Round = qh.Round
    AND dh.Driver = qh.Driver
)

SELECT
  Year,
  Round,
  Circuit,
  Driver,
  
  COALESCE(driver_avg_position_last_3, 15.0) as driver_avg_position_last_3,
  COALESCE(driver_avg_position_last_5, 15.0) as driver_avg_position_last_5,
  COALESCE(driver_avg_position_last_10, 15.0) as driver_avg_position_last_10,
  COALESCE(driver_points_last_3, 0.0) as driver_points_last_3,
  COALESCE(driver_points_last_5, 0.0) as driver_points_last_5,
  COALESCE(driver_points_last_10, 0.0) as driver_points_last_10,
  COALESCE(driver_quali_avg_last_3, 15.0) as driver_quali_avg_last_3,
  COALESCE(driver_quali_avg_last_5, 15.0) as driver_quali_avg_last_5,
  COALESCE(driver_quali_avg_last_10, 15.0) as driver_quali_avg_last_10

FROM computed_features
ORDER BY Year, Round, Driver;