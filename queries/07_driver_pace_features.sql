-- Driver Pace Metrics Features (Features 36-38)

DROP TABLE IF EXISTS f1_predictor.driver_pace_features;

CREATE TABLE f1_predictor.driver_pace_features AS

WITH race_order AS (
  SELECT DISTINCT
    Year,
    Round,
    Circuit,
    Year * 100 + Round as race_id
  FROM f1_predictor.race_results_clean
),

qualifying_data AS (
  SELECT 
    r.Year,
    r.Round,
    r.Circuit,
    r.Driver,
    r.Q1,
    r.Q2,
    r.Q3,
    ro.race_id
  FROM f1_predictor.race_results_clean r
  INNER JOIN race_order ro
    ON r.Year = ro.Year AND r.Round = ro.Round
  WHERE r.SessionType = 'Qualifying'
),

-- Find pole position (fastest Q3) for each race
pole_times AS (
  SELECT
    Year,
    Round,
    Circuit,
    race_id,
    MIN(Q3) as pole_time
  FROM qualifying_data
  WHERE Q3 IS NOT NULL
  GROUP BY Year, Round, Circuit, race_id
),

-- Calculate delta to pole for each driver
quali_pace_deltas AS (
  SELECT
    qd.Year,
    qd.Round,
    qd.Circuit,
    qd.Driver,
    qd.race_id,
    qd.Q3,
    pt.pole_time,
    (qd.Q3 - pt.pole_time) as delta_to_pole
  FROM qualifying_data qd
  LEFT JOIN pole_times pt
    ON qd.Year = pt.Year
    AND qd.Round = pt.Round
  WHERE qd.Q3 IS NOT NULL
),

-- Aggregate quali pace history
quali_pace_history AS (
  SELECT
    curr.Year,
    curr.Round,
    curr.Circuit,
    curr.Driver,
    curr.race_id,
    ARRAY_AGG(
      STRUCT(
        hist.delta_to_pole,
        hist.race_id
      )
      ORDER BY hist.race_id DESC
      LIMIT 5
    ) as quali_delta_history
  FROM (SELECT DISTINCT Year, Round, Circuit, Driver, race_id FROM qualifying_data) curr
  LEFT JOIN quali_pace_deltas hist
    ON hist.Driver = curr.Driver
    AND hist.race_id < curr.race_id
    AND hist.delta_to_pole IS NOT NULL
  GROUP BY curr.Year, curr.Round, curr.Circuit, curr.Driver, curr.race_id
),

-- Get race lap times for pace analysis
race_lap_times AS (
  SELECT
    l.Year,
    l.Round,
    l.Circuit,
    l.Driver,
    l.LapTimeSeconds,
    ro.race_id
  FROM f1_predictor.lap_times_clean l
  INNER JOIN race_order ro
    ON l.Year = ro.Year AND l.Round = ro.Round
  WHERE l.SessionType = 'Race'
    AND l.LapTimeSeconds IS NOT NULL
    AND l.LapTimeSeconds >= 60
    AND l.LapTimeSeconds <= 180
    -- Clean laps only (exclude first lap, last lap, pit laps)
    AND l.LapNumber > 1
    AND l.TrackStatus = '1'  -- Green flag
),

-- Find fastest lap per race
fastest_race_laps AS (
  SELECT
    Year,
    Round,
    Circuit,
    race_id,
    MIN(LapTimeSeconds) as fastest_lap
  FROM race_lap_times
  GROUP BY Year, Round, Circuit, race_id
),

-- Calculate each driver's average race pace vs fastest
driver_race_pace AS (
  SELECT
    rlt.Year,
    rlt.Round,
    rlt.Circuit,
    rlt.Driver,
    rlt.race_id,
    AVG(rlt.LapTimeSeconds) as avg_lap_time,
    frl.fastest_lap,
    AVG(rlt.LapTimeSeconds) - frl.fastest_lap as avg_delta_to_fastest
  FROM race_lap_times rlt
  LEFT JOIN fastest_race_laps frl
    ON rlt.Year = frl.Year
    AND rlt.Round = frl.Round
  GROUP BY rlt.Year, rlt.Round, rlt.Circuit, rlt.Driver, rlt.race_id, frl.fastest_lap
),

-- Aggregate race pace history
race_pace_history AS (
  SELECT
    curr.Year,
    curr.Round,
    curr.Circuit,
    curr.Driver,
    curr.race_id,
    ARRAY_AGG(
      STRUCT(
        hist.avg_delta_to_fastest,
        hist.race_id
      )
      ORDER BY hist.race_id DESC
      LIMIT 5
    ) as race_pace_delta_history
  FROM (SELECT DISTINCT Year, Round, Circuit, Driver, race_id FROM qualifying_data) curr
  LEFT JOIN driver_race_pace hist
    ON hist.Driver = curr.Driver
    AND hist.race_id < curr.race_id
    AND hist.avg_delta_to_fastest IS NOT NULL
  GROUP BY curr.Year, curr.Round, curr.Circuit, curr.Driver, curr.race_id
),

-- Calculate weekend improvement (Q1 to Q3)
weekend_improvement AS (
  SELECT
    Year,
    Round,
    Circuit,
    Driver,
    race_id,
    Q1,
    Q3,
    -- Improvement is negative (Q3 faster than Q1)
    CASE 
      WHEN Q1 IS NOT NULL AND Q3 IS NOT NULL 
      THEN (Q3 - Q1)
      ELSE NULL
    END as q1_to_q3_improvement
  FROM qualifying_data
),

computed_features AS (
  SELECT
    qph.Year,
    qph.Round,
    qph.Circuit,
    qph.Driver,
    
    -- FEATURE 36: Average qualifying pace delta to pole (last 5)
    (
      SELECT AVG(h.delta_to_pole)
      FROM UNNEST(qph.quali_delta_history) h
    ) as driver_quali_pace_delta_to_pole,
    
    -- FEATURE 37: Average race pace delta to fastest (last 5)
    (
      SELECT AVG(h.avg_delta_to_fastest)
      FROM UNNEST(rph.race_pace_delta_history) h
    ) as driver_race_pace_delta_to_fastest,
    
    -- FEATURE 38: Weekend improvement (Q1 to Q3)
    wi.q1_to_q3_improvement as driver_weekend_improvement
    
  FROM quali_pace_history qph
  LEFT JOIN race_pace_history rph
    ON qph.Year = rph.Year
    AND qph.Round = rph.Round
    AND qph.Driver = rph.Driver
  LEFT JOIN weekend_improvement wi
    ON qph.Year = wi.Year
    AND qph.Round = wi.Round
    AND qph.Driver = wi.Driver
)

SELECT
  Year,
  Round,
  Circuit,
  Driver,
  
  -- Feature 36: Avg seconds off pole (last 5 qualifications)
  COALESCE(driver_quali_pace_delta_to_pole, 1.0) as driver_quali_pace_delta_to_pole,
  
  -- Feature 37: Avg seconds off fastest race lap (last 5)
  COALESCE(driver_race_pace_delta_to_fastest, 2.0) as driver_race_pace_delta_to_fastest,
  
  -- Feature 38: Q1 to Q3 improvement (negative = improvement)
  COALESCE(driver_weekend_improvement, 0.0) as driver_weekend_improvement

FROM computed_features
ORDER BY Year, Round, Driver;