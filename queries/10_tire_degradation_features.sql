-- Tire Degradation Features (~10 features)
-- Tire life, degradation rates, compound performance

DROP TABLE IF EXISTS f1_predictor.tire_degradation_features;

CREATE TABLE f1_predictor.tire_degradation_features AS

WITH race_order AS (
  SELECT DISTINCT
    Year,
    Round,
    Circuit,
    Year * 100 + Round as race_id
  FROM f1_predictor.race_results_clean
),

-- Get lap data with tire information
lap_tire_data AS (
  SELECT
    l.Year,
    l.Round,
    l.Circuit,
    l.Driver,
    l.Team,
    l.LapNumber,
    l.LapTimeSeconds,
    l.Compound,
    l.TyreLife,
    l.Stint,
    ro.race_id
  FROM f1_predictor.lap_times_clean l
  INNER JOIN race_order ro
    ON l.Year = ro.Year AND l.Round = ro.Round
  WHERE l.SessionType = 'Race'
    AND l.LapTimeSeconds IS NOT NULL
    AND l.LapTimeSeconds BETWEEN 60 AND 180
    AND l.Compound IS NOT NULL
),

-- Calculate tire stint lengths (laps per tire set)
tire_stint_lengths AS (
  SELECT
    Year,
    Round,
    Circuit,
    Driver,
    Team,
    Stint,
    Compound,
    race_id,
    MAX(TyreLife) as stint_length
  FROM lap_tire_data
  GROUP BY Year, Round, Circuit, Driver, Team, Stint, Compound, race_id
),

-- Driver tire life history at each circuit
driver_circuit_tire_history AS (
  SELECT
    curr.Year,
    curr.Round,
    curr.Circuit,
    curr.Driver,
    curr.race_id,
    ARRAY_AGG(
      STRUCT(
        hist.stint_length,
        hist.Compound,
        hist.race_id
      )
      ORDER BY hist.race_id DESC
    ) as tire_history
  FROM (SELECT DISTINCT Year, Round, Circuit, Driver, race_id FROM tire_stint_lengths) curr
  LEFT JOIN tire_stint_lengths hist
    ON hist.Driver = curr.Driver
    AND hist.Circuit = curr.Circuit
    AND hist.race_id < curr.race_id
  GROUP BY curr.Year, curr.Round, curr.Circuit, curr.Driver, curr.race_id
),

-- Circuit average tire life by compound
circuit_compound_averages AS (
  SELECT
    Circuit,
    Compound,
    AVG(stint_length) as avg_stint_length
  FROM tire_stint_lengths
  GROUP BY Circuit, Compound
),

-- Driver tire degradation rate (lap time increase per lap on same tire)
tire_deg_calculation AS (
  SELECT
    Year,
    Round,
    Circuit,
    Driver,
    Stint,
    race_id,
    -- Calculate slope of lap times vs tire life
    CASE
      WHEN COUNT(*) >= 3 THEN
        (COUNT(*) * SUM(TyreLife * LapTimeSeconds) - SUM(TyreLife) * SUM(LapTimeSeconds)) /
        NULLIF(COUNT(*) * SUM(TyreLife * TyreLife) - SUM(TyreLife) * SUM(TyreLife), 0)
      ELSE 0.0
    END as deg_rate_per_lap
  FROM lap_tire_data
  WHERE TyreLife >= 5  -- Only consider laps after tire warm-up
  GROUP BY Year, Round, Circuit, Driver, Stint, race_id
),

driver_tire_deg_history AS (
  SELECT
    curr.Year,
    curr.Round,
    curr.Circuit,
    curr.Driver,
    curr.race_id,
    ARRAY_AGG(
      STRUCT(
        hist.deg_rate_per_lap,
        hist.race_id
      )
      ORDER BY hist.race_id DESC
      LIMIT 5
    ) as deg_history
  FROM (SELECT DISTINCT Year, Round, Circuit, Driver, race_id FROM tire_deg_calculation) curr
  LEFT JOIN tire_deg_calculation hist
    ON hist.Driver = curr.Driver
    AND hist.race_id < curr.race_id
    AND ABS(hist.deg_rate_per_lap) < 1.0  -- Filter outliers
  GROUP BY curr.Year, curr.Round, curr.Circuit, curr.Driver, curr.race_id
),

-- Team tire degradation at circuit
team_circuit_tire_deg AS (
  SELECT
    curr.Year,
    curr.Round,
    curr.Circuit,
    curr.Team,
    curr.race_id,
    ARRAY_AGG(
      STRUCT(
        hist.deg_rate_per_lap,
        hist.race_id
      )
      ORDER BY hist.race_id DESC
      LIMIT 3
    ) as team_deg_history
  FROM (SELECT DISTINCT Year, Round, Circuit, Team, race_id FROM tire_deg_calculation tdc
        INNER JOIN lap_tire_data ltd USING (Year, Round, Circuit, Driver, race_id)) curr
  LEFT JOIN (
    SELECT tdc.*, ltd.Team
    FROM tire_deg_calculation tdc
    INNER JOIN lap_tire_data ltd USING (Year, Round, Circuit, Driver, race_id)
  ) hist
    ON hist.Team = curr.Team
    AND hist.Circuit = curr.Circuit
    AND hist.race_id < curr.race_id
    AND ABS(hist.deg_rate_per_lap) < 1.0
  GROUP BY curr.Year, curr.Round, curr.Circuit, curr.Team, curr.race_id
),

-- Pit stop counts per race (for expected stop strategy)
pit_stop_counts AS (
  SELECT
    p.Year,
    p.Round,
    p.Circuit,
    p.Driver,
    ro.race_id,
    COUNT(*) as pit_count
  FROM f1_predictor.pit_stops_clean p
  INNER JOIN race_order ro
    ON p.Year = ro.Year AND p.Round = ro.Round
  WHERE p.PitDurationSeconds BETWEEN 1.5 AND 30
  GROUP BY p.Year, p.Round, p.Circuit, p.Driver, ro.race_id
),

circuit_pit_strategy AS (
  SELECT
    Circuit,
    AVG(pit_count) as avg_pit_stops,
    STDDEV(pit_count) as pit_stop_variation
  FROM pit_stop_counts
  GROUP BY Circuit
),

computed_features AS (
  SELECT
    dcth.Year,
    dcth.Round,
    dcth.Circuit,
    dcth.Driver,
    
    -- Feature: Average tire life at this circuit
    (
      SELECT AVG(h.stint_length)
      FROM UNNEST(dcth.tire_history) h
    ) as driver_avg_tire_life_this_circuit,
    
    -- Feature: Driver tire deg rate (lap time delta per lap)
    (
      SELECT AVG(h.deg_rate_per_lap)
      FROM UNNEST(dtdh.deg_history) h
    ) as driver_tire_deg_rate_per_lap,
    
    -- Feature: Circuit avg tire life by compound (will take SOFT as reference)
    (
      SELECT avg_stint_length
      FROM circuit_compound_averages
      WHERE Circuit = dcth.Circuit
        AND Compound = 'SOFT'
    ) as circuit_avg_tire_life_soft,
    
    (
      SELECT avg_stint_length
      FROM circuit_compound_averages
      WHERE Circuit = dcth.Circuit
        AND Compound = 'MEDIUM'
    ) as circuit_avg_tire_life_medium,
    
    (
      SELECT avg_stint_length
      FROM circuit_compound_averages
      WHERE Circuit = dcth.Circuit
        AND Compound = 'HARD'
    ) as circuit_avg_tire_life_hard,
    
    -- Feature: Team tire deg rate at this circuit
    (
      SELECT AVG(h.deg_rate_per_lap)
      FROM UNNEST(tctd.team_deg_history) h
    ) as team_tire_deg_rate_this_circuit,
    
    -- Feature: Expected pit stop count at circuit
    cps.avg_pit_stops as circuit_expected_pit_stops,
    
    -- Feature: Circuit tire deg severity (high/medium/low based on avg deg rate)
    CASE
      WHEN cps.avg_pit_stops >= 2.5 THEN 3  -- High deg
      WHEN cps.avg_pit_stops >= 1.5 THEN 2  -- Medium deg
      ELSE 1  -- Low deg
    END as circuit_tire_deg_severity
    
  FROM driver_circuit_tire_history dcth
  LEFT JOIN driver_tire_deg_history dtdh
    ON dcth.Year = dtdh.Year
    AND dcth.Round = dtdh.Round
    AND dcth.Driver = dtdh.Driver
  LEFT JOIN team_circuit_tire_deg tctd
    ON dcth.Year = tctd.Year
    AND dcth.Round = tctd.Round
    AND dcth.Circuit = tctd.Circuit
  INNER JOIN lap_tire_data ltd
    ON dcth.Year = ltd.Year
    AND dcth.Round = ltd.Round
    AND dcth.Driver = ltd.Driver
  LEFT JOIN circuit_pit_strategy cps
    ON dcth.Circuit = cps.Circuit
)

SELECT
  Year,
  Round,
  Circuit,
  Driver,
  
  -- Tire life metrics
  COALESCE(driver_avg_tire_life_this_circuit, 20.0) as driver_avg_tire_life_this_circuit,
  COALESCE(driver_tire_deg_rate_per_lap, 0.05) as driver_tire_deg_rate_per_lap,
  
  -- Circuit compound averages
  COALESCE(circuit_avg_tire_life_soft, 15.0) as circuit_avg_tire_life_soft,
  COALESCE(circuit_avg_tire_life_medium, 25.0) as circuit_avg_tire_life_medium,
  COALESCE(circuit_avg_tire_life_hard, 35.0) as circuit_avg_tire_life_hard,
  
  -- Team deg rate
  COALESCE(team_tire_deg_rate_this_circuit, 0.05) as team_tire_deg_rate_this_circuit,
  
  -- Strategy
  COALESCE(circuit_expected_pit_stops, 1.5) as circuit_expected_pit_stops,
  COALESCE(circuit_tire_deg_severity, 2) as circuit_tire_deg_severity

FROM computed_features
-- Deduplicate (one row per driver per race)
QUALIFY ROW_NUMBER() OVER (PARTITION BY Year, Round, Driver ORDER BY Circuit) = 1
ORDER BY Year, Round, Driver;