-- Query 17: Advanced Race Context Features
-- Adds 9 features: grid penalties, sprint results, historical precedent, championship pressure

CREATE OR REPLACE TABLE f1_predictor.advanced_race_context_features AS

WITH race_order AS (
  SELECT DISTINCT
    Year,
    Round,
    ROW_NUMBER() OVER (ORDER BY Year, Round) as race_sequence
  FROM f1_predictor.race_results_clean
  WHERE SessionType = 'Race'
),

-- Grid penalties detection (compare quali position to grid position)
grid_penalties AS (
  SELECT
    rr_race.Year,
    rr_race.Round,
    rr_race.Driver,
    
    -- Qualifying position
    rr_quali.Position as quali_position,
    
    -- Grid position (after penalties)
    rr_race.GridPosition as grid_position,
    
    -- Calculate penalty (positive = dropped positions)
    GREATEST(0, rr_race.GridPosition - rr_quali.Position) as grid_penalty_positions,
    
    -- Boolean flag
    CASE WHEN rr_race.GridPosition > rr_quali.Position THEN 1 ELSE 0 END as has_grid_penalty
    
  FROM f1_predictor.race_results_clean rr_race
  LEFT JOIN f1_predictor.race_results_clean rr_quali
    ON rr_race.Year = rr_quali.Year
    AND rr_race.Round = rr_quali.Round
    AND rr_race.Driver = rr_quali.Driver
    AND rr_quali.SessionType = 'Qualifying'
  WHERE rr_race.SessionType = 'Race'
    AND rr_race.GridPosition IS NOT NULL
),

-- Sprint race results (if applicable)
sprint_results AS (
  SELECT
    Year,
    Round,
    Driver,
    Position as sprint_position,
    COALESCE(Points, 0) as sprint_points
  FROM f1_predictor.race_results_clean
  WHERE SessionType = 'Sprint'
    AND Position IS NOT NULL
),

-- Historical precedent: average finish position from this grid slot at this circuit
historical_precedent_circuit AS (
  SELECT
    rr.Year,
    rr.Round,
    rr.Circuit,
    rr.Driver,
    rr.GridPosition,
    
    -- Average position achieved from this grid slot at this circuit (historically)
    AVG(rr_hist.Position) as historical_precedent_position
    
  FROM f1_predictor.race_results_clean rr
  LEFT JOIN f1_predictor.race_results_clean rr_hist
    ON rr.Circuit = rr_hist.Circuit
    AND ABS(rr.GridPosition - rr_hist.GridPosition) <= 1  -- Same or adjacent grid slot
    AND rr_hist.SessionType = 'Race'
    AND rr_hist.Position IS NOT NULL
    AND (rr_hist.Year < rr.Year OR (rr_hist.Year = rr.Year AND rr_hist.Round < rr.Round))
  WHERE rr.SessionType = 'Race'
    AND rr.GridPosition IS NOT NULL
  GROUP BY rr.Year, rr.Round, rr.Circuit, rr.Driver, rr.GridPosition
),

-- Historical precedent: team's average result from this grid position at this circuit
historical_precedent_team AS (
  SELECT
    rr.Year,
    rr.Round,
    rr.Circuit,
    rr.Team,
    rr.Driver,
    rr.GridPosition,
    
    -- Team's historical performance from this grid slot here
    AVG(rr_hist.Position) as historical_precedent_same_team
    
  FROM f1_predictor.race_results_clean rr
  LEFT JOIN f1_predictor.race_results_clean rr_hist
    ON rr.Circuit = rr_hist.Circuit
    AND rr.Team = rr_hist.Team
    AND ABS(rr.GridPosition - rr_hist.GridPosition) <= 1
    AND rr_hist.SessionType = 'Race'
    AND rr_hist.Position IS NOT NULL
    AND (rr_hist.Year < rr.Year OR (rr_hist.Year = rr.Year AND rr_hist.Round < rr.Round))
  WHERE rr.SessionType = 'Race'
    AND rr.GridPosition IS NOT NULL
  GROUP BY rr.Year, rr.Round, rr.Circuit, rr.Team, rr.Driver, rr.GridPosition
),

-- Field average from each grid position (overall historical precedent)
historical_precedent_field AS (
  SELECT
    rr.Year,
    rr.Round,
    rr.Driver,
    rr.GridPosition,
    
    -- Field average: what do drivers typically finish from this grid slot?
    AVG(rr_hist.Position) as historical_precedent_field_position
    
  FROM f1_predictor.race_results_clean rr
  LEFT JOIN f1_predictor.race_results_clean rr_hist
    ON ABS(rr.GridPosition - rr_hist.GridPosition) <= 1
    AND rr_hist.SessionType = 'Race'
    AND rr_hist.Position IS NOT NULL
    AND (rr_hist.Year < rr.Year OR (rr_hist.Year = rr.Year AND rr_hist.Round < rr.Round))
  WHERE rr.SessionType = 'Race'
    AND rr.GridPosition IS NOT NULL
  GROUP BY rr.Year, rr.Round, rr.Driver, rr.GridPosition
),

-- Driver points before each race
driver_points_before_race AS (
  SELECT
    rr.Year,
    rr.Round,
    rr.Driver,
    COALESCE(SUM(rr_prior.Points), 0) as points_before_race
  FROM f1_predictor.race_results_clean rr
  LEFT JOIN f1_predictor.race_results_clean rr_prior
    ON rr.Driver = rr_prior.Driver
    AND rr_prior.SessionType = 'Race'
    AND (rr_prior.Year < rr.Year OR (rr_prior.Year = rr.Year AND rr_prior.Round < rr.Round))
  WHERE rr.SessionType = 'Race'
  GROUP BY rr.Year, rr.Round, rr.Driver
),

-- Championship leader points for each race
championship_leader_points AS (
  SELECT
    Year,
    Round,
    MAX(points_before_race) as leader_points
  FROM driver_points_before_race
  GROUP BY Year, Round
),

-- Season total rounds
season_rounds AS (
  SELECT
    Year,
    MAX(Round) as total_rounds
  FROM f1_predictor.race_results_clean
  WHERE SessionType = 'Race'
  GROUP BY Year
),

-- Championship battle intensity (points gap to nearest rival)
championship_pressure AS (
  SELECT
    dpbr1.Year,
    dpbr1.Round,
    dpbr1.Driver,
    
    -- Points gap to nearest rival (NULL if no rivals yet)
    MIN(ABS(dpbr1.points_before_race - dpbr2.points_before_race)) as championship_battle_intensity
    
  FROM driver_points_before_race dpbr1
  LEFT JOIN driver_points_before_race dpbr2
    ON dpbr1.Year = dpbr2.Year
    AND dpbr1.Round = dpbr2.Round
    AND dpbr1.Driver != dpbr2.Driver
  GROUP BY dpbr1.Year, dpbr1.Round, dpbr1.Driver
),

-- Must win pressure
must_win_flag AS (
  SELECT
    dpbr.Year,
    dpbr.Round,
    dpbr.Driver,
    
    -- Must win flag (>25 points behind with <5 races left)
    CASE 
      WHEN (clp.leader_points - dpbr.points_before_race) > 25
           AND (sr.total_rounds - dpbr.Round) < 5
      THEN 1
      ELSE 0
    END as must_win_pressure
    
  FROM driver_points_before_race dpbr
  LEFT JOIN championship_leader_points clp
    ON dpbr.Year = clp.Year AND dpbr.Round = clp.Round
  LEFT JOIN season_rounds sr
    ON dpbr.Year = sr.Year
)

SELECT
  rr.Year,
  rr.Round,
  rr.Driver,
  
  -- Feature 1-2: Grid penalties
  COALESCE(gp.grid_penalty_positions, 0) as grid_penalty_positions,
  COALESCE(gp.has_grid_penalty, 0) as has_grid_penalty,
  
  -- Feature 3-4: Sprint race results
  COALESCE(sr.sprint_position, 0) as sprint_race_position,
  COALESCE(sr.sprint_points, 0) as sprint_race_points,
  
  -- Feature 5-7: Historical precedent
  COALESCE(hpc.historical_precedent_position, rr.GridPosition) as historical_precedent_position,
  COALESCE(hpt.historical_precedent_same_team, rr.GridPosition) as historical_precedent_same_team,
  COALESCE(hpf.historical_precedent_field_position, rr.GridPosition) as historical_precedent_field_position,
  
  -- Feature 8-9: Championship pressure
  COALESCE(cp.championship_battle_intensity, 100.0) as championship_battle_intensity,
  COALESCE(mw.must_win_pressure, 0) as must_win_pressure

FROM f1_predictor.race_results_clean rr
INNER JOIN race_order ro
  ON rr.Year = ro.Year AND rr.Round = ro.Round
LEFT JOIN grid_penalties gp
  ON rr.Year = gp.Year AND rr.Round = gp.Round AND rr.Driver = gp.Driver
LEFT JOIN sprint_results sr
  ON rr.Year = sr.Year AND rr.Round = sr.Round AND rr.Driver = sr.Driver
LEFT JOIN historical_precedent_circuit hpc
  ON rr.Year = hpc.Year AND rr.Round = hpc.Round AND rr.Driver = hpc.Driver
LEFT JOIN historical_precedent_team hpt
  ON rr.Year = hpt.Year AND rr.Round = hpt.Round AND rr.Driver = hpt.Driver
LEFT JOIN historical_precedent_field hpf
  ON rr.Year = hpf.Year AND rr.Round = hpf.Round AND rr.Driver = hpf.Driver
LEFT JOIN championship_pressure cp
  ON rr.Year = cp.Year AND rr.Round = cp.Round AND rr.Driver = cp.Driver
LEFT JOIN must_win_flag mw
  ON rr.Year = mw.Year AND rr.Round = mw.Round AND rr.Driver = mw.Driver

WHERE rr.SessionType = 'Race'

-- Deduplicate: one row per driver per race
QUALIFY ROW_NUMBER() OVER (PARTITION BY rr.Year, rr.Round, rr.Driver ORDER BY rr.Team) = 1

ORDER BY Year, Round, Driver;