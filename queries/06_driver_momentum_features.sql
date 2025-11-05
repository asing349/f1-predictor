-- Driver Momentum & Trend Features (Features 32-35)

DROP TABLE IF EXISTS f1_predictor.driver_momentum_features;

CREATE TABLE f1_predictor.driver_momentum_features AS

WITH race_order AS (
  SELECT DISTINCT
    Year,
    Round,
    Circuit,
    Year * 100 + Round as race_id
  FROM f1_predictor.race_results_clean
),

race_results AS (
  SELECT 
    r.Year,
    r.Round,
    r.Circuit,
    r.Driver,
    r.Team,
    r.Position,
    ro.race_id
  FROM f1_predictor.race_results_clean r
  INNER JOIN race_order ro
    ON r.Year = ro.Year AND r.Round = ro.Round
  WHERE r.SessionType = 'Race'
    AND r.Position IS NOT NULL
),

-- Aggregate race history for momentum calculation
momentum_history_aggregated AS (
  SELECT
    curr.Year,
    curr.Round,
    curr.Circuit,
    curr.Driver,
    curr.Team,
    curr.race_id,
    ARRAY_AGG(
      STRUCT(
        hist.Position,
        hist.Team,
        hist.race_id
      )
      ORDER BY hist.race_id DESC
      LIMIT 10
    ) as race_history
  FROM (SELECT DISTINCT Year, Round, Circuit, Driver, Team, race_id FROM race_results) curr
  LEFT JOIN race_results hist
    ON hist.Driver = curr.Driver
    AND hist.race_id < curr.race_id
  GROUP BY curr.Year, curr.Round, curr.Circuit, curr.Driver, curr.Team, curr.race_id
),

-- Find teammates for beat teammate rate
teammate_comparisons AS (
  SELECT
    a.Year,
    a.Round,
    a.Circuit,
    a.Driver as driver_a,
    a.Team,
    a.race_id,
    ARRAY_AGG(
      STRUCT(
        a.Position as pos_a,
        b.Position as pos_b,
        a.race_id
      )
      ORDER BY a.race_id DESC
      LIMIT 10
    ) as teammate_battles
  FROM race_results a
  INNER JOIN race_results b
    ON a.Year = b.Year
    AND a.Round = b.Round
    AND a.Team = b.Team
    AND a.Driver != b.Driver
    AND a.race_id = b.race_id
  GROUP BY a.Year, a.Round, a.Circuit, a.Driver, a.Team, a.race_id
),

-- Calculate proper linear regression slope for form trend
form_trend_calc AS (
  SELECT
    Year,
    Round,
    Circuit,
    Driver,
    -- Calculate slope using least squares regression on last 5 races
    CASE
      WHEN COUNT(h.Position) >= 2 THEN
        (COUNT(*) * SUM(idx * h.Position) - SUM(idx) * SUM(h.Position)) /
        NULLIF(COUNT(*) * SUM(idx * idx) - SUM(idx) * SUM(idx), 0)
      ELSE 0.0
    END as form_slope
  FROM momentum_history_aggregated mh,
  UNNEST(ARRAY(SELECT h FROM UNNEST(mh.race_history) h LIMIT 5)) h WITH OFFSET idx
  GROUP BY Year, Round, Circuit, Driver
),

computed_features AS (
  SELECT
    mh.Year,
    mh.Round,
    mh.Circuit,
    mh.Driver,
    
    -- FEATURE 32: Form trend from proper linear regression
    ft.form_slope as driver_form_trend_slope,
    
    -- FEATURE 33: Podiums in last 10 races (P1-P3)
    (
      SELECT COUNTIF(h.Position <= 3)
      FROM UNNEST(mh.race_history) h
    ) as driver_podiums_last_10,
    
    -- FEATURE 34: Wins in last 10 races (P1)
    (
      SELECT COUNTIF(h.Position = 1)
      FROM UNNEST(mh.race_history) h
    ) as driver_wins_last_10,
    
    -- FEATURE 35: Beat teammate rate (last 10 races)
    (
      SELECT 
        COUNTIF(tb.pos_a < tb.pos_b) / NULLIF(COUNT(*), 0)
      FROM UNNEST(tc.teammate_battles) tb
    ) as driver_beat_teammate_rate_last_10
    
  FROM momentum_history_aggregated mh
  LEFT JOIN form_trend_calc ft
    ON mh.Year = ft.Year
    AND mh.Round = ft.Round
    AND mh.Driver = ft.Driver
  LEFT JOIN teammate_comparisons tc
    ON mh.Year = tc.Year
    AND mh.Round = tc.Round
    AND mh.Driver = tc.driver_a
)

SELECT
  Year,
  Round,
  Circuit,
  Driver,
  
  -- Feature 32: Form trend slope
  COALESCE(driver_form_trend_slope, 0.0) as driver_form_trend_slope,
  
  -- Feature 33: Recent podiums
  COALESCE(driver_podiums_last_10, 0) as driver_podiums_last_10,
  
  -- Feature 34: Recent wins
  COALESCE(driver_wins_last_10, 0) as driver_wins_last_10,
  
  -- Feature 35: Teammate battle win rate
  COALESCE(driver_beat_teammate_rate_last_10, 0.5) as driver_beat_teammate_rate_last_10

FROM computed_features
ORDER BY Year, Round, Driver;