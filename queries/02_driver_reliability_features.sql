-- Driver Reliability & Consistency Features (Features 10-16)

DROP TABLE IF EXISTS f1_predictor.driver_reliability_features;

CREATE TABLE f1_predictor.driver_reliability_features AS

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
    r.Points,
    r.Status,
    ro.race_id
  FROM f1_predictor.race_results_clean r
  INNER JOIN race_order ro
    ON r.Year = ro.Year AND r.Round = ro.Round
  WHERE r.SessionType = 'Race'
),

qualifying_results AS (
  SELECT 
    r.Year,
    r.Round,
    r.Driver,
    r.Team,
    r.Q3 as quali_time_seconds,
    ro.race_id
  FROM f1_predictor.race_results_clean r
  INNER JOIN race_order ro
    ON r.Year = ro.Year AND r.Round = ro.Round
  WHERE r.SessionType = 'Qualifying'
    AND r.Q3 IS NOT NULL
),

-- Pre-compute teammate deltas
teammate_deltas_history AS (
  SELECT
    curr.Year,
    curr.Round,
    curr.Driver,
    curr.race_id,
    ARRAY_AGG(
      STRUCT(
        (a.quali_time_seconds - b.quali_time_seconds) as delta_seconds
      )
      ORDER BY hist_race.race_id DESC
      LIMIT 10
    ) as teammate_delta_history
  FROM (SELECT DISTINCT Year, Round, Driver, race_id FROM race_results) curr
  CROSS JOIN race_order hist_race
  LEFT JOIN qualifying_results a
    ON a.Driver = curr.Driver
    AND a.race_id = hist_race.race_id
    AND hist_race.race_id < curr.race_id
  LEFT JOIN qualifying_results b
    ON b.Team = a.Team
    AND b.race_id = a.race_id
    AND b.Driver != a.Driver
  WHERE a.quali_time_seconds IS NOT NULL
    AND b.quali_time_seconds IS NOT NULL
  GROUP BY curr.Year, curr.Round, curr.Driver, curr.race_id
),

-- Pre-compute race history for reliability metrics
race_history_aggregated AS (
  SELECT
    curr.Year,
    curr.Round,
    curr.Circuit,
    curr.Driver,
    curr.race_id,
    ARRAY_AGG(
      STRUCT(
        hist.Position,
        hist.Status,
        hist.race_id
      )
      ORDER BY hist.race_id DESC
      LIMIT 20
    ) as race_history
  FROM (SELECT DISTINCT Year, Round, Circuit, Driver, race_id FROM race_results) curr
  LEFT JOIN race_results hist
    ON hist.Driver = curr.Driver
    AND hist.race_id < curr.race_id
  GROUP BY curr.Year, curr.Round, curr.Circuit, curr.Driver, curr.race_id
),

computed_features AS (
  SELECT
    rh.Year,
    rh.Round,
    rh.Circuit,
    rh.Driver,
    
    -- FEATURE 10: Average qualifying delta vs teammate
    (
      SELECT AVG(td.delta_seconds)
      FROM UNNEST(tdh.teammate_delta_history) td
    ) as driver_quali_vs_teammate_delta,
    
    -- FEATURE 11: Overall DNF rate (last 20)
    (
      SELECT 
        COUNTIF(h.Status NOT IN ('Finished', '+1 Lap', '+2 Laps', '+3 Laps')) / COUNT(*)
      FROM UNNEST(rh.race_history) h
    ) as driver_dnf_rate_last_20,
    
    -- FEATURE 12: Mechanical DNF rate
    (
      SELECT 
        COUNTIF(
          h.Status IN (
            'Retired', 'Engine', 'Gearbox', 'Hydraulics', 'Electrical',
            'Power Unit', 'Transmission', 'Brakes', 'Suspension',
            'Clutch', 'Exhaust', 'Fuel system', 'Overheating',
            'Wheel', 'Wheel nut', 'Puncture'
          )
        ) / COUNT(*)
      FROM UNNEST(rh.race_history) h
    ) as driver_mechanical_dnf_rate,
    
    -- FEATURE 13: Crash DNF rate
    (
      SELECT 
        COUNTIF(
          h.Status IN ('Accident', 'Collision', 'Spun off', 'Damage', 'Crash')
        ) / COUNT(*)
      FROM UNNEST(rh.race_history) h
    ) as driver_crash_dnf_rate,
    
    -- FEATURE 14: Incident DNF rate
    (
      SELECT 
        COUNTIF(
          h.Status IN ('Collision', 'Collision damage')
        ) / COUNT(*)
      FROM UNNEST(rh.race_history) h
    ) as driver_incident_dnf_rate,
    
    -- FEATURE 15: Position standard deviation (last 10)
    (
      SELECT STDDEV(h.Position)
      FROM UNNEST(ARRAY(SELECT h FROM UNNEST(rh.race_history) h WHERE h.Position IS NOT NULL LIMIT 10)) h
    ) as driver_position_std_dev_last_10,
    
    -- FEATURE 16: Points scoring rate (last 20)
    (
      SELECT 
        COUNTIF(h.Position <= 10 AND h.Position IS NOT NULL) / 
        NULLIF(COUNTIF(h.Position IS NOT NULL), 0)
      FROM UNNEST(rh.race_history) h
    ) as driver_points_scoring_rate_last_20
    
  FROM race_history_aggregated rh
  LEFT JOIN teammate_deltas_history tdh
    ON rh.Year = tdh.Year
    AND rh.Round = tdh.Round
    AND rh.Driver = tdh.Driver
)

SELECT
  Year,
  Round,
  Circuit,
  Driver,
  
  COALESCE(driver_quali_vs_teammate_delta, 0.0) as driver_quali_vs_teammate_delta,
  COALESCE(driver_dnf_rate_last_20, 0.0) as driver_dnf_rate_last_20,
  COALESCE(driver_mechanical_dnf_rate, 0.0) as driver_mechanical_dnf_rate,
  COALESCE(driver_crash_dnf_rate, 0.0) as driver_crash_dnf_rate,
  COALESCE(driver_incident_dnf_rate, 0.0) as driver_incident_dnf_rate,
  COALESCE(driver_position_std_dev_last_10, 5.0) as driver_position_std_dev_last_10,
  COALESCE(driver_points_scoring_rate_last_20, 0.0) as driver_points_scoring_rate_last_20

FROM computed_features
ORDER BY Year, Round, Driver;