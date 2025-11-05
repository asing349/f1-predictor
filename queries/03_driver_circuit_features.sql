-- Driver Circuit-Specific Performance Features (Features 17-24)

DROP TABLE IF EXISTS f1_predictor.driver_circuit_features;

CREATE TABLE f1_predictor.driver_circuit_features AS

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
    r.Position,
    ro.race_id
  FROM f1_predictor.race_results_clean r
  INNER JOIN race_order ro
    ON r.Year = ro.Year AND r.Round = ro.Round
  WHERE r.SessionType = 'Race'
    AND r.Position IS NOT NULL
),

-- Define circuit types based on circuit name
circuit_types AS (
  SELECT 
    Circuit,
    -- Street circuits
    CASE 
      WHEN Circuit LIKE '%Monaco%' OR
           Circuit LIKE '%Singapore%' OR
           Circuit LIKE '%Baku%' OR
           Circuit LIKE '%Azerbaijan%' OR
           Circuit LIKE '%Jeddah%' OR
           Circuit LIKE '%Saudi%' OR
           Circuit LIKE '%Miami%' OR
           Circuit LIKE '%Las Vegas%'
      THEN 'Street'
      ELSE NULL
    END as is_street,
    
    -- High-speed circuits
    CASE
      WHEN Circuit LIKE '%Monza%' OR
           Circuit LIKE '%Italian%' OR
           Circuit LIKE '%Spa%' OR
           Circuit LIKE '%Belgian%' OR
           Circuit LIKE '%Silverstone%' OR
           Circuit LIKE '%British%' OR
           Circuit LIKE '%Red Bull Ring%' OR
           Circuit LIKE '%Austrian%'
      THEN 'HighSpeed'
      ELSE NULL
    END as is_highspeed,
    
    -- Technical circuits
    CASE
      WHEN Circuit LIKE '%Monaco%' OR
           Circuit LIKE '%Hungary%' OR
           Circuit LIKE '%Hungarian%' OR
           Circuit LIKE '%Singapore%' OR
           Circuit LIKE '%Zandvoort%' OR
           Circuit LIKE '%Dutch%'
      THEN 'Technical'
      ELSE NULL
    END as is_technical
  FROM (SELECT DISTINCT Circuit FROM race_results)
),

races_with_types AS (
  SELECT 
    rr.*,
    ct.is_street,
    ct.is_highspeed,
    ct.is_technical
  FROM race_results rr
  LEFT JOIN circuit_types ct ON rr.Circuit = ct.Circuit
),

-- Feature 17-19: Historical performance at THIS specific circuit
circuit_history_aggregated AS (
  SELECT
    curr.Year,
    curr.Round,
    curr.Circuit,
    curr.Driver,
    curr.race_id,
    ARRAY_AGG(
      STRUCT(
        hist.Position,
        hist.race_id
      )
      ORDER BY hist.race_id DESC
    ) as same_circuit_history
  FROM (SELECT DISTINCT Year, Round, Circuit, Driver, race_id FROM races_with_types) curr
  LEFT JOIN races_with_types hist
    ON hist.Driver = curr.Driver
    AND hist.Circuit = curr.Circuit
    AND hist.race_id < curr.race_id
  GROUP BY curr.Year, curr.Round, curr.Circuit, curr.Driver, curr.race_id
),

-- Feature 20-22: Performance by circuit TYPE (career)
circuit_type_history AS (
  SELECT
    curr.Year,
    curr.Round,
    curr.Circuit,
    curr.Driver,
    curr.race_id,
    -- Street circuits history
    ARRAY_AGG(
      IF(hist.is_street IS NOT NULL, STRUCT(hist.Position, hist.race_id), NULL)
      IGNORE NULLS
      ORDER BY hist.race_id DESC
    ) as street_circuit_history,
    -- High-speed circuits history
    ARRAY_AGG(
      IF(hist.is_highspeed IS NOT NULL, STRUCT(hist.Position, hist.race_id), NULL)
      IGNORE NULLS
      ORDER BY hist.race_id DESC
    ) as highspeed_circuit_history,
    -- Technical circuits history
    ARRAY_AGG(
      IF(hist.is_technical IS NOT NULL, STRUCT(hist.Position, hist.race_id), NULL)
      IGNORE NULLS
      ORDER BY hist.race_id DESC
    ) as technical_circuit_history
  FROM (SELECT DISTINCT Year, Round, Circuit, Driver, race_id FROM races_with_types) curr
  LEFT JOIN races_with_types hist
    ON hist.Driver = curr.Driver
    AND hist.race_id < curr.race_id
  GROUP BY curr.Year, curr.Round, curr.Circuit, curr.Driver, curr.race_id
),

computed_features AS (
  SELECT
    ch.Year,
    ch.Round,
    ch.Circuit,
    ch.Driver,
    
    -- FEATURE 17: Career average position at THIS circuit
    (
      SELECT AVG(h.Position)
      FROM UNNEST(ch.same_circuit_history) h
    ) as driver_avg_position_this_circuit,
    
    -- FEATURE 18: Best position at THIS circuit
    (
      SELECT MIN(h.Position)
      FROM UNNEST(ch.same_circuit_history) h
    ) as driver_best_position_this_circuit,
    
    -- FEATURE 19: Number of races at THIS circuit (experience)
    (
      SELECT COUNT(*)
      FROM UNNEST(ch.same_circuit_history) h
    ) as driver_races_at_this_circuit,
    
    -- FEATURE 20: Average position at street circuits (career)
    (
      SELECT AVG(h.Position)
      FROM UNNEST(cth.street_circuit_history) h
    ) as driver_avg_position_street_circuits,
    
    -- FEATURE 21: Average position at high-speed circuits (career)
    (
      SELECT AVG(h.Position)
      FROM UNNEST(cth.highspeed_circuit_history) h
    ) as driver_avg_position_highspeed_circuits,
    
    -- FEATURE 22: Average position at technical circuits (career)
    (
      SELECT AVG(h.Position)
      FROM UNNEST(cth.technical_circuit_history) h
    ) as driver_avg_position_technical_circuits,
    
    -- FEATURE 23: Recent street circuit average (last 3)
    (
      SELECT AVG(h.Position)
      FROM UNNEST(ARRAY(SELECT h FROM UNNEST(cth.street_circuit_history) h LIMIT 3)) h
    ) as driver_recent_street_avg,
    
    -- FEATURE 24: Recent high-speed circuit average (last 3)
    (
      SELECT AVG(h.Position)
      FROM UNNEST(ARRAY(SELECT h FROM UNNEST(cth.highspeed_circuit_history) h LIMIT 3)) h
    ) as driver_recent_highspeed_avg
    
  FROM circuit_history_aggregated ch
  LEFT JOIN circuit_type_history cth
    ON ch.Year = cth.Year
    AND ch.Round = cth.Round
    AND ch.Driver = cth.Driver
)

SELECT
  Year,
  Round,
  Circuit,
  Driver,
  
  -- Features 17-19: This circuit performance
  COALESCE(driver_avg_position_this_circuit, 15.0) as driver_avg_position_this_circuit,
  COALESCE(driver_best_position_this_circuit, 20.0) as driver_best_position_this_circuit,
  COALESCE(driver_races_at_this_circuit, 0) as driver_races_at_this_circuit,
  
  -- Features 20-22: Circuit type career averages
  COALESCE(driver_avg_position_street_circuits, 15.0) as driver_avg_position_street_circuits,
  COALESCE(driver_avg_position_highspeed_circuits, 15.0) as driver_avg_position_highspeed_circuits,
  COALESCE(driver_avg_position_technical_circuits, 15.0) as driver_avg_position_technical_circuits,
  
  -- Features 23-24: Recent circuit type performance
  COALESCE(driver_recent_street_avg, 15.0) as driver_recent_street_avg,
  COALESCE(driver_recent_highspeed_avg, 15.0) as driver_recent_highspeed_avg

FROM computed_features
ORDER BY Year, Round, Driver;