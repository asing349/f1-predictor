-- Query 11: Circuit Static Features (~20 features)
-- Creates static circuit characteristics that don't change race-to-race

DROP TABLE IF EXISTS `f1_predictor.circuit_static_features`;

CREATE TABLE `f1_predictor.circuit_static_features` AS

WITH race_order AS (
  SELECT DISTINCT
    Year,
    Round,
    Circuit,
    Year * 100 + Round as race_id
  FROM f1_predictor.race_results_clean
  WHERE SessionType = 'Race'
),

-- Get circuit-level lap statistics
circuit_lap_stats AS (
  SELECT 
    rr.Circuit,
    COUNT(DISTINCT lt.LapNumber) as lap_count,
    AVG(lt.SpeedST) as avg_speed,
    MAX(lt.SpeedST) as max_speed
  FROM f1_predictor.race_results_clean rr
  LEFT JOIN f1_predictor.lap_times_clean lt
    ON rr.Year = lt.Year 
    AND rr.Round = lt.Round
  WHERE rr.SessionType = 'Race'
    AND lt.SessionType = 'Race'
    AND lt.SpeedST IS NOT NULL
  GROUP BY rr.Circuit
),

-- Calculate overtaking from position changes
overtaking_per_race AS (
  SELECT
    Circuit,
    Year,
    Round,
    COUNTIF(ABS(Position - GridPosition) > 0) as overtakes_count
  FROM f1_predictor.race_results_clean
  WHERE SessionType = 'Race'
    AND Position IS NOT NULL
    AND GridPosition IS NOT NULL
  GROUP BY Circuit, Year, Round
),

circuit_overtake_avg AS (
  SELECT
    Circuit,
    AVG(overtakes_count) as circuit_avg_overtakes
  FROM overtaking_per_race
  GROUP BY Circuit
),

-- Manual circuit classifications
circuit_classifications AS (
  SELECT 
    Circuit,
    
    -- Street circuits
    CASE 
      WHEN Circuit LIKE '%Monaco%' 
        OR Circuit LIKE '%Singapore%' 
        OR Circuit LIKE '%Baku%' 
        OR Circuit LIKE '%Azerbaijan%'
        OR Circuit LIKE '%Jeddah%' 
        OR Circuit LIKE '%Saudi%' 
        OR Circuit LIKE '%Miami%' 
        OR Circuit LIKE '%Las Vegas%'
      THEN 1 ELSE 0
    END as is_street_circuit,
    
    -- High-speed circuits
    CASE
      WHEN Circuit LIKE '%Monza%' 
        OR Circuit LIKE '%Italian%'
        OR Circuit LIKE '%Spa%' 
        OR Circuit LIKE '%Belgian%'
        OR Circuit LIKE '%Silverstone%' 
        OR Circuit LIKE '%British%'
        OR Circuit LIKE '%Red Bull Ring%' 
        OR Circuit LIKE '%Austrian%'
      THEN 1 ELSE 0
    END as is_highspeed_circuit,
    
    -- Technical circuits
    CASE
      WHEN Circuit LIKE '%Monaco%' 
        OR Circuit LIKE '%Hungary%' 
        OR Circuit LIKE '%Hungarian%'
        OR Circuit LIKE '%Singapore%' 
        OR Circuit LIKE '%Zandvoort%' 
        OR Circuit LIKE '%Dutch%'
      THEN 1 ELSE 0
    END as is_technical_circuit,
    
    -- Power circuits
    CASE
      WHEN Circuit LIKE '%Monza%' 
        OR Circuit LIKE '%Italian%'
        OR Circuit LIKE '%Spa%' 
        OR Circuit LIKE '%Belgian%'
        OR Circuit LIKE '%Baku%' 
        OR Circuit LIKE '%Azerbaijan%'
        OR Circuit LIKE '%Jeddah%' 
        OR Circuit LIKE '%Saudi%'
      THEN 1 ELSE 0
    END as is_power_circuit,
    
    -- Circuit length (km)
    CASE
      WHEN Circuit LIKE '%Monaco%' THEN 3.337
      WHEN Circuit LIKE '%Spa%' OR Circuit LIKE '%Belgian%' THEN 7.004
      WHEN Circuit LIKE '%Silverstone%' OR Circuit LIKE '%British%' THEN 5.891
      WHEN Circuit LIKE '%Monza%' OR Circuit LIKE '%Italian%' THEN 5.793
      WHEN Circuit LIKE '%Suzuka%' OR Circuit LIKE '%Japanese%' THEN 5.807
      WHEN Circuit LIKE '%Jeddah%' OR Circuit LIKE '%Saudi%' THEN 6.174
      WHEN Circuit LIKE '%Bahrain%' THEN 5.412
      WHEN Circuit LIKE '%Austin%' OR Circuit LIKE '%United States%' THEN 5.513
      WHEN Circuit LIKE '%Zandvoort%' OR Circuit LIKE '%Dutch%' THEN 4.259
      WHEN Circuit LIKE '%Singapore%' THEN 5.063
      WHEN Circuit LIKE '%Hungary%' OR Circuit LIKE '%Hungarian%' THEN 4.381
      WHEN Circuit LIKE '%Abu Dhabi%' THEN 5.281
      ELSE 5.0
    END as circuit_length_km,
    
    -- Corner count
    CASE
      WHEN Circuit LIKE '%Monaco%' THEN 19
      WHEN Circuit LIKE '%Singapore%' THEN 23
      WHEN Circuit LIKE '%Suzuka%' OR Circuit LIKE '%Japanese%' THEN 18
      WHEN Circuit LIKE '%Silverstone%' OR Circuit LIKE '%British%' THEN 18
      WHEN Circuit LIKE '%Spa%' OR Circuit LIKE '%Belgian%' THEN 19
      WHEN Circuit LIKE '%Monza%' OR Circuit LIKE '%Italian%' THEN 11
      WHEN Circuit LIKE '%Hungary%' OR Circuit LIKE '%Hungarian%' THEN 14
      ELSE 16
    END as corner_count,
    
    -- DRS zones
    CASE
      WHEN Circuit LIKE '%Monza%' 
        OR Circuit LIKE '%Italian%'
        OR Circuit LIKE '%Spa%' 
        OR Circuit LIKE '%Belgian%'
        OR Circuit LIKE '%Silverstone%' 
        OR Circuit LIKE '%British%'
        OR Circuit LIKE '%Bahrain%' THEN 2
      WHEN Circuit LIKE '%Monaco%' THEN 1
      ELSE 2
    END as drs_zone_count,
    
    -- Tire degradation severity (1=low, 2=medium, 3=high)
    CASE
      WHEN Circuit LIKE '%Monaco%' 
        OR Circuit LIKE '%Hungary%' 
        OR Circuit LIKE '%Hungarian%'
        OR Circuit LIKE '%Singapore%' THEN 1
      WHEN Circuit LIKE '%Spain%' 
        OR Circuit LIKE '%Barcelona%'
        OR Circuit LIKE '%Spanish%'
        OR Circuit LIKE '%Abu Dhabi%' 
        OR Circuit LIKE '%Imola%'
        OR Circuit LIKE '%Emilia%' THEN 2
      WHEN Circuit LIKE '%Silverstone%' 
        OR Circuit LIKE '%British%'
        OR Circuit LIKE '%Bahrain%' 
        OR Circuit LIKE '%Austin%' 
        OR Circuit LIKE '%United States%'
        OR Circuit LIKE '%Suzuka%' 
        OR Circuit LIKE '%Japanese%' THEN 3
      ELSE 2
    END as tire_deg_severity,
    
    -- Pit time loss (seconds)
    CASE
      WHEN Circuit LIKE '%Monaco%' THEN 23.0
      WHEN Circuit LIKE '%Silverstone%' OR Circuit LIKE '%British%' THEN 20.0
      WHEN Circuit LIKE '%Spa%' OR Circuit LIKE '%Belgian%' THEN 22.0
      WHEN Circuit LIKE '%Monza%' OR Circuit LIKE '%Italian%' THEN 19.5
      ELSE 21.0
    END as pit_loss_time_seconds,
    
    -- Safety car probability
    CASE
      WHEN Circuit LIKE '%Monaco%' 
        OR Circuit LIKE '%Singapore%' 
        OR Circuit LIKE '%Baku%' 
        OR Circuit LIKE '%Azerbaijan%'
        OR Circuit LIKE '%Saudi%' 
        OR Circuit LIKE '%Jeddah%' THEN 0.75
      WHEN Circuit LIKE '%Spa%' 
        OR Circuit LIKE '%Belgian%'
        OR Circuit LIKE '%Silverstone%' 
        OR Circuit LIKE '%British%' THEN 0.50
      WHEN Circuit LIKE '%Monza%' 
        OR Circuit LIKE '%Italian%'
        OR Circuit LIKE '%Bahrain%' THEN 0.35
      ELSE 0.45
    END as safety_car_probability,
    
    -- Elevation change (meters)
    CASE
      WHEN Circuit LIKE '%Spa%' OR Circuit LIKE '%Belgian%' THEN 102.0
      WHEN Circuit LIKE '%Austin%' OR Circuit LIKE '%United States%' THEN 41.0
      WHEN Circuit LIKE '%Red Bull%' OR Circuit LIKE '%Austrian%' THEN 65.0
      WHEN Circuit LIKE '%Interlagos%' OR Circuit LIKE '%São Paulo%' OR Circuit LIKE '%Brazil%' THEN 42.0
      ELSE 10.0
    END as elevation_change_meters,
    
    -- Overtaking difficulty (1=easy, 5=very hard)
    CASE
      WHEN Circuit LIKE '%Monza%' 
        OR Circuit LIKE '%Italian%'
        OR Circuit LIKE '%Bahrain%' 
        OR Circuit LIKE '%Shanghai%' 
        OR Circuit LIKE '%Chinese%'
        OR Circuit LIKE '%Austin%' 
        OR Circuit LIKE '%United States%' THEN 2
      WHEN Circuit LIKE '%Silverstone%' 
        OR Circuit LIKE '%British%'
        OR Circuit LIKE '%Spa%' 
        OR Circuit LIKE '%Belgian%' THEN 3
      WHEN Circuit LIKE '%Hungary%' 
        OR Circuit LIKE '%Hungarian%'
        OR Circuit LIKE '%Singapore%' 
        OR Circuit LIKE '%Zandvoort%'
        OR Circuit LIKE '%Dutch%' THEN 4
      WHEN Circuit LIKE '%Monaco%' THEN 5
      ELSE 3
    END as overtaking_difficulty
    
  FROM (SELECT DISTINCT Circuit FROM f1_predictor.race_results_clean WHERE SessionType = 'Race')
)

-- Final join and output
SELECT 
  rr.Year,
  rr.Round,
  rr.Circuit,
  rr.Driver,
  
  -- Circuit physical characteristics
  COALESCE(cc.circuit_length_km, 5.0) as circuit_length_km,
  COALESCE(cc.corner_count, 16) as circuit_corner_count,
  COALESCE(cls.lap_count, 55) as circuit_lap_count,
  COALESCE(cls.avg_speed, 200.0) as circuit_avg_speed_kmh,
  COALESCE(cls.max_speed, 320.0) as circuit_max_speed_kmh,
  COALESCE(cc.elevation_change_meters, 10.0) as circuit_elevation_change_m,
  
  -- Overtaking metrics
  COALESCE(coa.circuit_avg_overtakes, 15.0) as circuit_avg_overtakes_per_race,
  COALESCE(coa.circuit_avg_overtakes / NULLIF(cls.lap_count, 0), 0.3) as circuit_overtakes_per_lap,
  COALESCE(cc.overtaking_difficulty, 3) as circuit_overtaking_difficulty,
  COALESCE(1.0 / NULLIF(cc.overtaking_difficulty, 0), 0.33) as circuit_overtaking_ease_score,
  
  -- Safety car
  COALESCE(cc.safety_car_probability, 0.45) as circuit_safety_car_probability,
  
  -- DRS zones
  COALESCE(cc.drs_zone_count, 2) as circuit_drs_zone_count,
  
  -- Circuit type classifications
  COALESCE(cc.is_street_circuit, 0) as circuit_is_street,
  COALESCE(cc.is_highspeed_circuit, 0) as circuit_is_highspeed,
  COALESCE(cc.is_technical_circuit, 0) as circuit_is_technical,
  COALESCE(cc.is_power_circuit, 0) as circuit_is_power,
  
  -- Strategy metrics
  COALESCE(cc.tire_deg_severity, 2) as circuit_tire_deg_severity_level,
  COALESCE(cc.pit_loss_time_seconds, 21.0) as circuit_pit_loss_seconds,
  
  -- Derived metrics
  COALESCE(cc.circuit_length_km * cls.lap_count, 275.0) as circuit_total_race_distance_km,
  
  -- Circuit speed category (1=slow, 2=medium, 3=fast)
  CASE
    WHEN cls.avg_speed < 180 THEN 1
    WHEN cls.avg_speed < 220 THEN 2
    ELSE 3
  END as circuit_speed_category

FROM f1_predictor.race_results_clean rr
LEFT JOIN circuit_lap_stats cls
  ON rr.Circuit = cls.Circuit
LEFT JOIN circuit_overtake_avg coa
  ON rr.Circuit = coa.Circuit
LEFT JOIN circuit_classifications cc
  ON rr.Circuit = cc.Circuit

WHERE rr.SessionType = 'Race'

-- Deduplicate (one row per driver per race)
QUALIFY ROW_NUMBER() OVER (PARTITION BY Year, Round, Driver ORDER BY Circuit) = 1

ORDER BY Year, Round, Driver;