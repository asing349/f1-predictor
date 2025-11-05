-- Query 15: Advanced Team Features
-- Adds ~9 features: performance trends, reliability, circuit-specific, speed characteristics

CREATE OR REPLACE TABLE f1_predictor.advanced_team_features AS

WITH race_order AS (
  SELECT DISTINCT
    Year,
    Round,
    ROW_NUMBER() OVER (ORDER BY Year, Round) as race_sequence
  FROM f1_predictor.race_results_clean
  WHERE SessionType = 'Race'
),

-- Team performance trend (last 5 races)
team_recent_trend AS (
  SELECT
    rr.Year,
    rr.Round,
    rr.Team,
    AVG(rr_recent.Position) as avg_position_last_5
  FROM f1_predictor.race_results_clean rr
  INNER JOIN race_order ro ON rr.Year = ro.Year AND rr.Round = ro.Round
  LEFT JOIN f1_predictor.race_results_clean rr_recent
    ON rr.Team = rr_recent.Team
    AND rr_recent.SessionType = 'Race'
    AND rr_recent.Position IS NOT NULL
    AND (rr_recent.Year < rr.Year OR (rr_recent.Year = rr.Year AND rr_recent.Round < rr.Round))
  INNER JOIN race_order ro_recent
    ON rr_recent.Year = ro_recent.Year AND rr_recent.Round = ro_recent.Round
    AND ro_recent.race_sequence BETWEEN ro.race_sequence - 5 AND ro.race_sequence - 1
  WHERE rr.SessionType = 'Race'
  GROUP BY rr.Year, rr.Round, rr.Team
),

-- Power unit reliability (PU-related DNF rate)
pu_reliability AS (
  SELECT
    rr.Year,
    rr.Round,
    rr.Team,
    AVG(
      CASE 
        WHEN rr_hist.Status IN ('Engine', 'Gearbox', 'Hydraulics', 'Power Unit', 'ERS', 'Transmission')
        THEN 1.0
        ELSE 0.0
      END
    ) as pu_dnf_rate
  FROM f1_predictor.race_results_clean rr
  LEFT JOIN f1_predictor.race_results_clean rr_hist
    ON rr.Team = rr_hist.Team
    AND rr_hist.SessionType = 'Race'
    AND (rr_hist.Year < rr.Year OR (rr_hist.Year = rr.Year AND rr_hist.Round < rr.Round))
  WHERE rr.SessionType = 'Race'
  GROUP BY rr.Year, rr.Round, rr.Team
),

-- Circuit-specific team performance
circuit_team_history AS (
  SELECT
    rr.Year,
    rr.Round,
    rr.Circuit,
    rr.Team,
    
    -- Average position at this circuit (historical)
    AVG(rr_hist.Position) as team_avg_position_this_circuit,
    
    -- Podium rate at this circuit
    AVG(CASE WHEN rr_hist.Position <= 3 THEN 1.0 ELSE 0.0 END) as team_podium_rate_this_circuit,
    
    -- Qualifying performance at this circuit
    AVG(rr_hist.GridPosition) as team_avg_quali_this_circuit
    
  FROM f1_predictor.race_results_clean rr
  LEFT JOIN f1_predictor.race_results_clean rr_hist
    ON rr.Team = rr_hist.Team
    AND rr.Circuit = rr_hist.Circuit
    AND rr_hist.SessionType = 'Race'
    AND rr_hist.Position IS NOT NULL
    AND (rr_hist.Year < rr.Year OR (rr_hist.Year = rr.Year AND rr_hist.Round < rr.Round))
  WHERE rr.SessionType = 'Race'
  GROUP BY rr.Year, rr.Round, rr.Circuit, rr.Team
),

-- Team speed characteristics (from lap data)
team_speed_profile AS (
  SELECT
    lt.Year,
    lt.Round,
    lt.Team,
    
    -- Straight line speed (finish line speed trap)
    AVG(lt.SpeedFL) as team_straight_line_speed,
    
    -- Overall speed average across all speed traps
    AVG((COALESCE(lt.SpeedI1, 0) + COALESCE(lt.SpeedI2, 0) + COALESCE(lt.SpeedFL, 0) + COALESCE(lt.SpeedST, 0)) / 4) as team_avg_speed
    
  FROM f1_predictor.lap_times_clean lt
  WHERE lt.SessionType = 'Race'
    AND lt.SpeedFL IS NOT NULL
  GROUP BY lt.Year, lt.Round, lt.Team
),

-- Team development rate (position improvement over season)
team_development AS (
  SELECT
    rr.Year,
    rr.Round,
    rr.Team,
    
    -- Compare first 5 races vs last 5 races of season
    AVG(CASE WHEN rr_early.Round <= 5 THEN rr_early.Position ELSE NULL END) - 
    AVG(CASE WHEN rr_late.Round >= (SELECT MAX(Round) - 4 FROM f1_predictor.race_results_clean WHERE Year = rr.Year) 
         THEN rr_late.Position ELSE NULL END) as team_development_rate
    
  FROM f1_predictor.race_results_clean rr
  LEFT JOIN f1_predictor.race_results_clean rr_early
    ON rr.Team = rr_early.Team
    AND rr_early.Year = rr.Year
    AND rr_early.SessionType = 'Race'
    AND rr_early.Position IS NOT NULL
  LEFT JOIN f1_predictor.race_results_clean rr_late
    ON rr.Team = rr_late.Team
    AND rr_late.Year = rr.Year
    AND rr_late.SessionType = 'Race'
    AND rr_late.Position IS NOT NULL
  WHERE rr.SessionType = 'Race'
  GROUP BY rr.Year, rr.Round, rr.Team
),

-- Budget tier classification
team_budget_tier AS (
  SELECT DISTINCT
    Team,
    CASE
      WHEN Team IN ('Red Bull Racing', 'Mercedes', 'Ferrari') THEN 1  -- Top tier
      WHEN Team IN ('McLaren', 'Alpine', 'Aston Martin', 'Racing Point') THEN 2  -- Mid tier
      ELSE 3  -- Backmarker tier
    END as budget_tier
  FROM f1_predictor.race_results_clean
)

SELECT
  rr.Year,
  rr.Round,
  rr.Driver,
  rr.Team,
  
  -- Feature 1: Team performance trend (last 5 races avg)
  COALESCE(trt.avg_position_last_5, 10.0) as team_performance_trend_last_5,
  
  -- Feature 2: Power unit reliability rate
  COALESCE(pu.pu_dnf_rate, 0.05) as power_unit_reliability_rate,
  
  -- Feature 3-5: Circuit-specific team performance
  COALESCE(cth.team_avg_position_this_circuit, 10.0) as team_avg_position_this_circuit,
  COALESCE(cth.team_podium_rate_this_circuit, 0.0) as team_podium_rate_this_circuit,
  COALESCE(cth.team_avg_quali_this_circuit, 10.0) as team_quali_performance_this_circuit,
  
  -- Feature 6-7: Speed characteristics
  COALESCE(tsp.team_straight_line_speed, 300.0) as team_straight_line_speed,
  COALESCE(tsp.team_avg_speed, 250.0) as team_avg_speed,
  
  -- Feature 8: Development rate
  COALESCE(td.team_development_rate, 0.0) as team_development_rate,
  
  -- Feature 9: Budget tier (1=top, 2=mid, 3=back)
  COALESCE(tbt.budget_tier, 2) as team_budget_tier

FROM f1_predictor.race_results_clean rr
INNER JOIN race_order ro ON rr.Year = ro.Year AND rr.Round = ro.Round
LEFT JOIN team_recent_trend trt 
  ON rr.Year = trt.Year AND rr.Round = trt.Round AND rr.Team = trt.Team
LEFT JOIN pu_reliability pu
  ON rr.Year = pu.Year AND rr.Round = pu.Round AND rr.Team = pu.Team
LEFT JOIN circuit_team_history cth
  ON rr.Year = cth.Year AND rr.Round = cth.Round AND rr.Team = cth.Team
LEFT JOIN team_speed_profile tsp
  ON rr.Year = tsp.Year AND rr.Round = tsp.Round AND rr.Team = tsp.Team
LEFT JOIN team_development td
  ON rr.Year = td.Year AND rr.Round = td.Round AND rr.Team = td.Team
LEFT JOIN team_budget_tier tbt
  ON rr.Team = tbt.Team

WHERE rr.SessionType = 'Race'

-- Deduplicate: one row per driver per race
QUALIFY ROW_NUMBER() OVER (PARTITION BY Year, Round, Driver ORDER BY Team) = 1

ORDER BY Year, Round, Driver;