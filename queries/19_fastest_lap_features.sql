-- Query 19: Fastest Lap Features
-- Adds ~10 features: fastest lap prediction capabilities

CREATE OR REPLACE TABLE f1_predictor.fastest_lap_features AS

WITH race_order AS (
  SELECT DISTINCT
    Year,
    Round,
    ROW_NUMBER() OVER (ORDER BY Year, Round) as race_sequence
  FROM f1_predictor.race_results_clean
  WHERE SessionType = 'Race'
),

-- Identify who set fastest lap in each race
fastest_lap_setter AS (
  SELECT
    Year,
    Round,
    Driver,
    MIN(LapTimeSeconds) as fastest_lap_time
  FROM f1_predictor.lap_times_clean
  WHERE SessionType = 'Race'
    AND LapTimeSeconds IS NOT NULL
    AND TrackStatus = '1'  -- Green flag only
  GROUP BY Year, Round, Driver
  QUALIFY ROW_NUMBER() OVER (PARTITION BY Year, Round ORDER BY MIN(LapTimeSeconds)) = 1
),

-- Driver fastest lap rate (career)
driver_fastest_lap_rate AS (
  SELECT
    rr.Year,
    rr.Round,
    rr.Driver,
    
    -- % of races where driver set fastest lap
    AVG(CASE WHEN fls.Driver IS NOT NULL THEN 1.0 ELSE 0.0 END) as driver_fastest_lap_rate,
    
    -- Count of fastest laps
    SUM(CASE WHEN fls.Driver IS NOT NULL THEN 1 ELSE 0 END) as driver_fastest_lap_count
    
  FROM f1_predictor.race_results_clean rr
  LEFT JOIN f1_predictor.race_results_clean rr_prior
    ON rr.Driver = rr_prior.Driver
    AND rr_prior.SessionType = 'Race'
    AND (rr_prior.Year < rr.Year OR (rr_prior.Year = rr.Year AND rr_prior.Round < rr.Round))
  LEFT JOIN fastest_lap_setter fls
    ON rr_prior.Year = fls.Year
    AND rr_prior.Round = fls.Round
    AND rr_prior.Driver = fls.Driver
  WHERE rr.SessionType = 'Race'
  GROUP BY rr.Year, rr.Round, rr.Driver
),

-- Team fastest lap rate
team_fastest_lap_rate AS (
  SELECT
    rr.Year,
    rr.Round,
    rr.Team,
    
    -- % of races where team set fastest lap
    AVG(CASE WHEN fls.Driver IS NOT NULL THEN 1.0 ELSE 0.0 END) as team_fastest_lap_rate
    
  FROM f1_predictor.race_results_clean rr
  LEFT JOIN f1_predictor.race_results_clean rr_prior
    ON rr.Team = rr_prior.Team
    AND rr_prior.SessionType = 'Race'
    AND (rr_prior.Year < rr.Year OR (rr_prior.Year = rr.Year AND rr_prior.Round < rr.Round))
  LEFT JOIN fastest_lap_setter fls
    ON rr_prior.Year = fls.Year
    AND rr_prior.Round = fls.Round
    AND rr_prior.Driver = fls.Driver
  WHERE rr.SessionType = 'Race'
  GROUP BY rr.Year, rr.Round, rr.Team
),

-- Driver single-lap pace vs average race pace
driver_single_lap_ability AS (
  SELECT
    lt.Year,
    lt.Round,
    lt.Driver,
    
    -- Best lap vs average lap delta (lower = better one-lap pace)
    MIN(lt.LapTimeSeconds) - AVG(lt.LapTimeSeconds) as driver_best_lap_vs_avg_delta,
    
    -- Consistency (std dev of lap times)
    STDDEV(lt.LapTimeSeconds) as driver_lap_time_consistency
    
  FROM f1_predictor.lap_times_clean lt
  WHERE lt.SessionType = 'Race'
    AND lt.LapTimeSeconds IS NOT NULL
    AND lt.TrackStatus = '1'
  GROUP BY lt.Year, lt.Round, lt.Driver
),

-- Circuit fastest lap timing patterns
circuit_fastest_lap_timing AS (
  SELECT
    rr.Year,
    rr.Round,
    rr.Circuit,
    
    -- Average lap number when fastest lap is set
    AVG(lt.LapNumber) as circuit_avg_fastest_lap_lap_number,
    
    -- Is fastest lap typically set early or late?
    -- Late race = higher lap number
    CASE
      WHEN AVG(lt.LapNumber) > 40 THEN 1.0  -- Late race
      WHEN AVG(lt.LapNumber) < 20 THEN 0.0  -- Early race
      ELSE 0.5  -- Mid race
    END as circuit_fastest_lap_late_race_indicator
    
  FROM f1_predictor.race_results_clean rr
  LEFT JOIN fastest_lap_setter fls
    ON rr.Year = fls.Year AND rr.Round = fls.Round
  LEFT JOIN f1_predictor.lap_times_clean lt
    ON fls.Year = lt.Year
    AND fls.Round = lt.Round
    AND fls.Driver = lt.Driver
    AND ABS(lt.LapTimeSeconds - fls.fastest_lap_time) < 0.1  -- Match fastest lap
  WHERE rr.SessionType = 'Race'
  GROUP BY rr.Year, rr.Round, rr.Circuit
),

-- Driver late-race pace (final 10 laps performance)
driver_late_race_pace AS (
  SELECT
    rr.Year,
    rr.Round,
    rr.Driver,
    
    -- Average pace in final 10 laps vs overall average
    -- Negative = faster late (good for fastest lap)
    AVG(CASE WHEN lt.LapNumber >= (SELECT MAX(LapNumber) - 10 FROM f1_predictor.lap_times_clean WHERE Year = lt.Year AND Round = lt.Round)
         THEN lt.LapTimeSeconds ELSE NULL END) - 
    AVG(lt.LapTimeSeconds) as driver_late_race_pace_delta
    
  FROM f1_predictor.race_results_clean rr
  LEFT JOIN f1_predictor.lap_times_clean lt
    ON rr.Driver = lt.Driver
    AND lt.SessionType = 'Race'
    AND lt.LapTimeSeconds IS NOT NULL
    AND (lt.Year < rr.Year OR (lt.Year = rr.Year AND lt.Round < rr.Round))
  WHERE rr.SessionType = 'Race'
  GROUP BY rr.Year, rr.Round, rr.Driver
),

-- Circuit traffic density (harder to get free air = harder to set FL)
circuit_traffic_density AS (
  SELECT
    Year,
    Round,
    Circuit,
    
    -- Average overtaking difficulty (higher = more traffic)
    -- Use position changes as proxy
    AVG(ABS(rr_race.Position - rr_race.GridPosition)) as circuit_position_volatility
    
  FROM f1_predictor.race_results_clean rr_race
  WHERE rr_race.SessionType = 'Race'
    AND rr_race.Position IS NOT NULL
    AND rr_race.GridPosition IS NOT NULL
  GROUP BY Year, Round, Circuit
),

-- Driver fastest lap at this circuit (historical)
driver_circuit_fastest_lap_history AS (
  SELECT
    rr.Year,
    rr.Round,
    rr.Circuit,
    rr.Driver,
    
    -- Has driver ever set fastest lap at this circuit?
    MAX(CASE WHEN fls.Driver IS NOT NULL THEN 1 ELSE 0 END) as driver_has_set_FL_this_circuit,
    
    -- Count of fastest laps at this circuit
    SUM(CASE WHEN fls.Driver IS NOT NULL THEN 1 ELSE 0 END) as driver_FL_count_this_circuit
    
  FROM f1_predictor.race_results_clean rr
  LEFT JOIN f1_predictor.race_results_clean rr_prior
    ON rr.Circuit = rr_prior.Circuit
    AND rr.Driver = rr_prior.Driver
    AND rr_prior.SessionType = 'Race'
    AND (rr_prior.Year < rr.Year OR (rr_prior.Year = rr.Year AND rr_prior.Round < rr.Round))
  LEFT JOIN fastest_lap_setter fls
    ON rr_prior.Year = fls.Year
    AND rr_prior.Round = fls.Round
    AND rr_prior.Driver = fls.Driver
  WHERE rr.SessionType = 'Race'
  GROUP BY rr.Year, rr.Round, rr.Circuit, rr.Driver
),

-- Team fastest lap priority (do they chase the fastest lap point?)
team_fastest_lap_priority AS (
  SELECT
    rr.Year,
    rr.Round,
    rr.Team,
    
    -- Team's fastest lap rate when NOT in podium positions
    -- High = team chases FL even when not winning
    AVG(CASE 
      WHEN rr_prior.Position > 3 AND fls.Driver IS NOT NULL THEN 1.0
      ELSE 0.0
    END) as team_fastest_lap_priority_score
    
  FROM f1_predictor.race_results_clean rr
  LEFT JOIN f1_predictor.race_results_clean rr_prior
    ON rr.Team = rr_prior.Team
    AND rr_prior.SessionType = 'Race'
    AND (rr_prior.Year < rr.Year OR (rr_prior.Year = rr.Year AND rr_prior.Round < rr.Round))
  LEFT JOIN fastest_lap_setter fls
    ON rr_prior.Year = fls.Year
    AND rr_prior.Round = fls.Round
    AND rr_prior.Driver = fls.Driver
  WHERE rr.SessionType = 'Race'
  GROUP BY rr.Year, rr.Round, rr.Team
)

SELECT
  rr.Year,
  rr.Round,
  rr.Driver,
  
  -- Feature 1-2: Driver fastest lap capability
  COALESCE(dflr.driver_fastest_lap_rate, 0.05) as driver_fastest_lap_rate,
  COALESCE(dflr.driver_fastest_lap_count, 0) as driver_fastest_lap_count,
  
  -- Feature 3: Team fastest lap rate
  COALESCE(tflr.team_fastest_lap_rate, 0.05) as team_fastest_lap_rate,
  
  -- Feature 4-5: Single lap pace ability
  COALESCE(dsla.driver_best_lap_vs_avg_delta, -2.0) as driver_best_lap_vs_avg_delta,
  COALESCE(dsla.driver_lap_time_consistency, 1.5) as driver_lap_time_consistency,
  
  -- Feature 6-7: Circuit fastest lap patterns
  COALESCE(cflt.circuit_avg_fastest_lap_lap_number, 35.0) as circuit_avg_fastest_lap_lap_number,
  COALESCE(cflt.circuit_fastest_lap_late_race_indicator, 0.5) as circuit_fastest_lap_late_race_indicator,
  
  -- Feature 8: Late race pace
  COALESCE(dlrp.driver_late_race_pace_delta, 0.0) as driver_late_race_pace_delta,
  
  -- Feature 9: Circuit traffic
  COALESCE(ctd.circuit_position_volatility, 3.0) as circuit_position_volatility,
  
  -- Feature 10-11: Circuit-specific history
  COALESCE(dcflh.driver_has_set_FL_this_circuit, 0) as driver_has_set_FL_this_circuit,
  COALESCE(dcflh.driver_FL_count_this_circuit, 0) as driver_FL_count_this_circuit,
  
  -- Feature 12: Team priority
  COALESCE(tflp.team_fastest_lap_priority_score, 0.0) as team_fastest_lap_priority_score

FROM f1_predictor.race_results_clean rr
INNER JOIN race_order ro ON rr.Year = ro.Year AND rr.Round = ro.Round
LEFT JOIN driver_fastest_lap_rate dflr
  ON rr.Year = dflr.Year AND rr.Round = dflr.Round AND rr.Driver = dflr.Driver
LEFT JOIN team_fastest_lap_rate tflr
  ON rr.Year = tflr.Year AND rr.Round = tflr.Round AND rr.Team = tflr.Team
LEFT JOIN driver_single_lap_ability dsla
  ON rr.Year = dsla.Year AND rr.Round = dsla.Round AND rr.Driver = dsla.Driver
LEFT JOIN circuit_fastest_lap_timing cflt
  ON rr.Year = cflt.Year AND rr.Round = cflt.Round
LEFT JOIN driver_late_race_pace dlrp
  ON rr.Year = dlrp.Year AND rr.Round = dlrp.Round AND rr.Driver = dlrp.Driver
LEFT JOIN circuit_traffic_density ctd
  ON rr.Year = ctd.Year AND rr.Round = ctd.Round
LEFT JOIN driver_circuit_fastest_lap_history dcflh
  ON rr.Year = dcflh.Year AND rr.Round = dcflh.Round AND rr.Driver = dcflh.Driver
LEFT JOIN team_fastest_lap_priority tflp
  ON rr.Year = tflp.Year AND rr.Round = tflp.Round AND rr.Team = tflp.Team

WHERE rr.SessionType = 'Race'

-- Deduplicate: one row per driver per race
QUALIFY ROW_NUMBER() OVER (PARTITION BY rr.Year, rr.Round, rr.Driver ORDER BY rr.Team) = 1

ORDER BY Year, Round, Driver;