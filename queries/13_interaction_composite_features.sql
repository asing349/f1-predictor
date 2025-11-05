-- Query 13: Interaction & Composite Features (~15-20 features)
-- Combines base features to create derived/interaction features

DROP TABLE IF EXISTS `f1_predictor.interaction_composite_features`;

CREATE TABLE `f1_predictor.interaction_composite_features` AS

WITH driver_teams AS (
  -- Get each driver's team for proper team feature join
  SELECT DISTINCT
    Year,
    Round,
    Driver,
    Team
  FROM `f1_predictor.race_results_clean`
  WHERE SessionType = 'Race'
),

base_features AS (
  -- Gather key features from other tables for interaction calculations
  SELECT
    df.Year,
    df.Round,
    df.Circuit,
    df.Driver,
    
    -- Driver features
    df.driver_avg_position_last_5,
    df.driver_points_last_5,
    df.driver_quali_avg_last_5,
    
    -- Circuit features
    dcf.driver_avg_position_this_circuit,
    
    -- Weather features
    dwf.driver_wet_dry_ratio,
    
    -- Championship features
    dchf.driver_championship_position,
    
    -- Reliability features
    drf.driver_dnf_rate_last_20,
    
    -- Team features (NOW PROPERLY JOINED WITH TEAM)
    tf.team_avg_position_last_5,
    tf.team_mechanical_dnf_rate_last_20,
    
    -- Race context
    rcf.grid_position,
    rcf.driver_championship_position_before_race,
    rcf.races_remaining_in_season,
    
    -- Circuit static
    csf.circuit_is_street,
    csf.circuit_lap_count,
    csf.circuit_overtaking_difficulty,
    
    -- Weather (check if wet race from weather table)
    COALESCE(
      (
        SELECT MAX(CASE WHEN w.Rainfall = TRUE THEN 1 ELSE 0 END)
        FROM `f1_predictor.weather_clean` w
        WHERE w.Year = df.Year
          AND w.Round = df.Round
          AND w.SessionType = 'Race'
      ),
      0
    ) as is_wet_race
    
  FROM `f1_predictor.driver_form_features` df
  INNER JOIN driver_teams dt
    ON df.Year = dt.Year AND df.Round = dt.Round AND df.Driver = dt.Driver
  LEFT JOIN `f1_predictor.driver_circuit_features` dcf
    ON df.Year = dcf.Year AND df.Round = dcf.Round AND df.Driver = dcf.Driver
  LEFT JOIN `f1_predictor.driver_weather_features` dwf
    ON df.Year = dwf.Year AND df.Round = dwf.Round AND df.Driver = dwf.Driver
  LEFT JOIN `f1_predictor.driver_championship_features` dchf
    ON df.Year = dchf.Year AND df.Round = dchf.Round AND df.Driver = dchf.Driver
  LEFT JOIN `f1_predictor.driver_reliability_features` drf
    ON df.Year = drf.Year AND df.Round = drf.Round AND df.Driver = drf.Driver
  LEFT JOIN `f1_predictor.team_constructor_features` tf
    ON df.Year = tf.Year AND df.Round = tf.Round AND dt.Team = tf.Team
  LEFT JOIN `f1_predictor.race_context_features` rcf
    ON df.Year = rcf.Year AND df.Round = rcf.Round AND df.Driver = rcf.Driver
  LEFT JOIN `f1_predictor.circuit_static_features` csf
    ON df.Year = csf.Year AND df.Round = csf.Round AND df.Driver = csf.Driver
)

SELECT
  Year,
  Round,
  Circuit,
  Driver,
  
  -- INTERACTION 1: Weather × Circuit Type
  CASE
    WHEN is_wet_race = 1 AND circuit_is_street = 1 THEN 3.0
    WHEN is_wet_race = 1 THEN 2.0
    WHEN circuit_is_street = 1 THEN 1.5
    ELSE 1.0
  END as weather_circuit_chaos_multiplier,
  
  -- INTERACTION 2: Form × Grid Position
  COALESCE(
    (1.0 / NULLIF(driver_avg_position_last_5, 0)) * (1.0 / NULLIF(grid_position, 0)),
    0.01
  ) as form_grid_interaction,
  
  -- INTERACTION 3: Reliability × Race Length
  COALESCE(
    driver_dnf_rate_last_20 * (circuit_lap_count / 55.0),
    0.1
  ) as reliability_race_length_risk,
  
  -- INTERACTION 4: Weather Performance Weight
  CASE
    WHEN is_wet_race = 1 THEN COALESCE(driver_wet_dry_ratio, 1.0)
    ELSE 1.0
  END as weather_performance_weight,
  
  -- INTERACTION 5: Overtaking Potential
  COALESCE(
    (20.0 - grid_position) * (1.0 / NULLIF(circuit_overtaking_difficulty, 0)),
    5.0
  ) as overtaking_potential_score,
  
  -- COMPOSITE 1: Overall Driver Form Score
  COALESCE(
    (1.0 / NULLIF(driver_avg_position_last_5, 0)) * 0.4 +
    (driver_points_last_5 / 125.0) * 0.3 +
    (1.0 / NULLIF(driver_quali_avg_last_5, 0)) * 0.2 +
    (1.0 - driver_dnf_rate_last_20) * 0.1,
    0.1
  ) as driver_form_composite_score,
  
  -- COMPOSITE 2: Team Form Score
  COALESCE(
    (1.0 / NULLIF(team_avg_position_last_5, 0)) * 0.6 +
    (1.0 - team_mechanical_dnf_rate_last_20) * 0.4,
    0.1
  ) as team_form_composite_score,
  
  -- COMPOSITE 3: Circuit Affinity Score
  COALESCE(
    (1.0 / NULLIF(driver_avg_position_this_circuit, 0)) * 0.6 +
    (1.0 / NULLIF(driver_avg_position_last_5, 0)) * 0.4,
    0.1
  ) as circuit_affinity_composite_score,
  
  -- COMPOSITE 4: Championship Pressure Score
  COALESCE(
    CASE
      WHEN driver_championship_position_before_race <= 3 THEN 1.0
      WHEN driver_championship_position_before_race <= 10 THEN 0.5
      ELSE 0.1
    END,
    0.1
  ) as championship_pressure_score,
  
  -- COMPOSITE 5: Grid Advantage Score
  COALESCE(
    1.0 - (grid_position / 20.0),
    0.0
  ) as grid_advantage_score,
  
  -- COMPOSITE 6: Overall Prediction Confidence
  COALESCE(
    (1.0 - driver_dnf_rate_last_20) * 0.3 +
    (1.0 / NULLIF(ABS(driver_avg_position_last_5 - driver_avg_position_this_circuit) + 1, 0)) * 0.3 +
    (1.0 / NULLIF(driver_championship_position, 0)) * 0.2 +
    (1.0 - CASE WHEN circuit_is_street = 1 THEN 0.3 ELSE 0 END) * 0.2,
    0.5
  ) as prediction_confidence_score,
  
  -- DERIVED 1: Expected Position Range
  GREATEST(1, CAST(grid_position - 5 AS INT64)) as optimistic_position_estimate,
  LEAST(20, CAST(grid_position + 5 AS INT64)) as pessimistic_position_estimate,
  
  -- DERIVED 2: Strategy Risk Score
  COALESCE(
    driver_dnf_rate_last_20 * 0.4 +
    (grid_position / 20.0) * 0.3 +
    (races_remaining_in_season / 24.0) * 0.3,
    0.3
  ) as strategy_risk_score,
  
  -- DERIVED 3: Race Finish Probability
  COALESCE(
    (1.0 - driver_dnf_rate_last_20) * 
    (1.0 - (circuit_lap_count - 55.0) / 100.0),
    0.8
  ) as race_finish_probability,
  
  -- DERIVED 4: Championship Impact Factor
  COALESCE(
    (races_remaining_in_season / 24.0) * 
    CASE 
      WHEN driver_championship_position_before_race <= 5 THEN 1.0
      WHEN driver_championship_position_before_race <= 10 THEN 0.5
      ELSE 0.1
    END,
    0.3
  ) as championship_impact_factor

FROM base_features

ORDER BY Year, Round, Driver;