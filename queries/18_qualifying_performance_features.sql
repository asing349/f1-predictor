-- Query 18: Qualifying Performance Features
-- Adds ~12 features: qualifying-specific performance metrics

CREATE OR REPLACE TABLE f1_predictor.qualifying_performance_features AS

WITH race_order AS (
  SELECT DISTINCT
    Year,
    Round,
    ROW_NUMBER() OVER (ORDER BY Year, Round) as race_sequence
  FROM f1_predictor.race_results_clean
  WHERE SessionType = 'Race'
),

-- Driver qualifying form (last 10 qualifications)
driver_quali_form AS (
  SELECT
    rr.Year,
    rr.Round,
    rr.Driver,
    
    -- Average qualifying position (last 10)
    AVG(rr_quali.Position) as driver_quali_avg_position_last_10,
    
    -- Consistency (std dev of quali positions)
    STDDEV(rr_quali.Position) as driver_quali_consistency_variance,
    
    -- Q3 appearance rate (top 10 in quali)
    AVG(CASE WHEN rr_quali.Position <= 10 THEN 1.0 ELSE 0.0 END) as driver_Q3_appearance_rate,
    
    -- Front row rate (P1 or P2)
    AVG(CASE WHEN rr_quali.Position <= 2 THEN 1.0 ELSE 0.0 END) as driver_front_row_rate
    
  FROM f1_predictor.race_results_clean rr
  INNER JOIN race_order ro ON rr.Year = ro.Year AND rr.Round = ro.Round
  LEFT JOIN f1_predictor.race_results_clean rr_quali
    ON rr.Driver = rr_quali.Driver
    AND rr_quali.SessionType = 'Qualifying'
    AND rr_quali.Position IS NOT NULL
    AND (rr_quali.Year < rr.Year OR (rr_quali.Year = rr.Year AND rr_quali.Round < rr.Round))
  INNER JOIN race_order ro_quali
    ON rr_quali.Year = ro_quali.Year AND rr_quali.Round = ro_quali.Round
    AND ro_quali.race_sequence BETWEEN ro.race_sequence - 10 AND ro.race_sequence - 1
  WHERE rr.SessionType = 'Race'
  GROUP BY rr.Year, rr.Round, rr.Driver
),

-- Qualifying vs Race performance comparison
quali_vs_race_delta AS (
  SELECT
    rr_race.Year,
    rr_race.Round,
    rr_race.Driver,
    
    -- Average gap between quali and race position (is driver better at quali or race?)
    -- Negative = better at quali, Positive = better at race
    AVG(rr_quali.Position - rr_race.Position) as driver_quali_vs_race_delta,
    
    -- Count races where driver improved from quali to race
    AVG(CASE WHEN rr_race.Position < rr_quali.Position THEN 1.0 ELSE 0.0 END) as driver_race_improvement_rate
    
  FROM f1_predictor.race_results_clean rr_race
  LEFT JOIN f1_predictor.race_results_clean rr_quali
    ON rr_race.Year = rr_quali.Year
    AND rr_race.Round = rr_quali.Round
    AND rr_race.Driver = rr_quali.Driver
    AND rr_quali.SessionType = 'Qualifying'
    AND rr_quali.Position IS NOT NULL
  WHERE rr_race.SessionType = 'Race'
    AND rr_race.Position IS NOT NULL
    AND (rr_quali.Year < rr_race.Year OR (rr_quali.Year = rr_race.Year AND rr_quali.Round < rr_race.Round))
  GROUP BY rr_race.Year, rr_race.Round, rr_race.Driver
),

-- Team qualifying performance vs race performance
team_quali_advantage AS (
  SELECT
    rr_race.Year,
    rr_race.Round,
    rr_race.Team,
    
    -- Team's average quali position vs race position
    -- Negative = team stronger in quali
    AVG(rr_quali.Position - rr_race.Position) as team_quali_performance_vs_race
    
  FROM f1_predictor.race_results_clean rr_race
  LEFT JOIN f1_predictor.race_results_clean rr_quali
    ON rr_race.Year = rr_quali.Year
    AND rr_race.Round = rr_quali.Round
    AND rr_race.Driver = rr_quali.Driver
    AND rr_quali.SessionType = 'Qualifying'
  WHERE rr_race.SessionType = 'Race'
    AND rr_race.Position IS NOT NULL
    AND rr_quali.Position IS NOT NULL
  GROUP BY rr_race.Year, rr_race.Round, rr_race.Team
),

-- Circuit qualifying difficulty (how tight is the field?)
circuit_quali_competitiveness AS (
  SELECT
    rr.Year,
    rr.Round,
    rr.Circuit,
    
    -- Standard deviation of quali positions (lower = more competitive)
    STDDEV(rr_quali.Position) as circuit_quali_position_spread
    
  FROM f1_predictor.race_results_clean rr
  LEFT JOIN f1_predictor.race_results_clean rr_quali
    ON rr.Year = rr_quali.Year
    AND rr.Round = rr_quali.Round
    AND rr_quali.SessionType = 'Qualifying'
    AND rr_quali.Position IS NOT NULL
  WHERE rr.SessionType = 'Race'
  GROUP BY rr.Year, rr.Round, rr.Circuit
),

-- Driver qualifying pace at this circuit historically
driver_circuit_quali_history AS (
  SELECT
    rr_race.Year,
    rr_race.Round,
    rr_race.Circuit,
    rr_race.Driver,
    
    -- Average qualifying position at this circuit
    AVG(rr_quali.Position) as driver_avg_quali_this_circuit,
    
    -- Best qualifying position at this circuit
    MIN(rr_quali.Position) as driver_best_quali_this_circuit,
    
    -- Number of times qualified at this circuit
    COUNT(*) as driver_quali_experience_this_circuit
    
  FROM f1_predictor.race_results_clean rr_race
  LEFT JOIN f1_predictor.race_results_clean rr_quali
    ON rr_race.Circuit = rr_quali.Circuit
    AND rr_race.Driver = rr_quali.Driver
    AND rr_quali.SessionType = 'Qualifying'
    AND rr_quali.Position IS NOT NULL
    AND (rr_quali.Year < rr_race.Year OR (rr_quali.Year = rr_race.Year AND rr_quali.Round < rr_race.Round))
  WHERE rr_race.SessionType = 'Race'
  GROUP BY rr_race.Year, rr_race.Round, rr_race.Circuit, rr_race.Driver
),

-- Weather sensitivity in qualifying
driver_quali_weather_performance AS (
  SELECT
    rr.Year,
    rr.Round,
    rr.Driver,
    
    -- Average quali position in wet vs dry
    AVG(CASE WHEN w.Rainfall = TRUE THEN rr_quali.Position ELSE NULL END) as driver_quali_wet_avg_position,
    AVG(CASE WHEN w.Rainfall = FALSE THEN rr_quali.Position ELSE NULL END) as driver_quali_dry_avg_position
    
  FROM f1_predictor.race_results_clean rr
  LEFT JOIN f1_predictor.race_results_clean rr_quali
    ON rr.Driver = rr_quali.Driver
    AND rr_quali.SessionType = 'Qualifying'
    AND rr_quali.Position IS NOT NULL
    AND (rr_quali.Year < rr.Year OR (rr_quali.Year = rr.Year AND rr_quali.Round < rr.Round))
  LEFT JOIN f1_predictor.weather_clean w
    ON rr_quali.Year = w.Year
    AND rr_quali.Round = w.Round
    AND w.SessionType = 'Qualifying'
  WHERE rr.SessionType = 'Race'
  GROUP BY rr.Year, rr.Round, rr.Driver
)

SELECT
  rr.Year,
  rr.Round,
  rr.Driver,
  
  -- Feature 1-4: Qualifying form
  COALESCE(dqf.driver_quali_avg_position_last_10, 10.0) as driver_quali_avg_position_last_10,
  COALESCE(dqf.driver_quali_consistency_variance, 3.0) as driver_quali_consistency_variance,
  COALESCE(dqf.driver_Q3_appearance_rate, 0.5) as driver_Q3_appearance_rate,
  COALESCE(dqf.driver_front_row_rate, 0.1) as driver_front_row_rate,
  
  -- Feature 5-6: Quali vs race strength
  COALESCE(qvrd.driver_quali_vs_race_delta, 0.0) as driver_quali_vs_race_delta,
  COALESCE(qvrd.driver_race_improvement_rate, 0.5) as driver_race_improvement_rate,
  
  -- Feature 7: Team quali advantage
  COALESCE(tqa.team_quali_performance_vs_race, 0.0) as team_quali_performance_vs_race,
  
  -- Feature 8: Circuit competitiveness
  COALESCE(cqc.circuit_quali_position_spread, 5.0) as circuit_quali_position_spread,
  
  -- Feature 9-11: Circuit-specific quali history
  COALESCE(dcqh.driver_avg_quali_this_circuit, 10.0) as driver_avg_quali_this_circuit,
  COALESCE(dcqh.driver_best_quali_this_circuit, 10) as driver_best_quali_this_circuit,
  COALESCE(dcqh.driver_quali_experience_this_circuit, 0) as driver_quali_experience_this_circuit,
  
  -- Feature 12: Weather sensitivity (delta between wet and dry)
  COALESCE(
    dqwp.driver_quali_wet_avg_position - dqwp.driver_quali_dry_avg_position,
    0.0
  ) as driver_quali_wet_vs_dry_delta

FROM f1_predictor.race_results_clean rr
INNER JOIN race_order ro ON rr.Year = ro.Year AND rr.Round = ro.Round
LEFT JOIN driver_quali_form dqf
  ON rr.Year = dqf.Year AND rr.Round = dqf.Round AND rr.Driver = dqf.Driver
LEFT JOIN quali_vs_race_delta qvrd
  ON rr.Year = qvrd.Year AND rr.Round = qvrd.Round AND rr.Driver = qvrd.Driver
LEFT JOIN team_quali_advantage tqa
  ON rr.Year = tqa.Year AND rr.Round = tqa.Round AND rr.Team = tqa.Team
LEFT JOIN circuit_quali_competitiveness cqc
  ON rr.Year = cqc.Year AND rr.Round = cqc.Round
LEFT JOIN driver_circuit_quali_history dcqh
  ON rr.Year = dcqh.Year AND rr.Round = dcqh.Round AND rr.Driver = dcqh.Driver
LEFT JOIN driver_quali_weather_performance dqwp
  ON rr.Year = dqwp.Year AND rr.Round = dqwp.Round AND rr.Driver = dqwp.Driver

WHERE rr.SessionType = 'Race'

-- Deduplicate: one row per driver per race
QUALIFY ROW_NUMBER() OVER (PARTITION BY rr.Year, rr.Round, rr.Driver ORDER BY rr.Team) = 1

ORDER BY Year, Round, Driver;