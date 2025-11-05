-- Team/Constructor Features (~25 features)
-- Team performance, reliability, pit stops, championship context

DROP TABLE IF EXISTS f1_predictor.team_constructor_features;

CREATE TABLE f1_predictor.team_constructor_features AS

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
    AND r.Position IS NOT NULL
),

-- Team points aggregation (both drivers combined)
team_race_results AS (
  SELECT
    Year,
    Round,
    Circuit,
    Team,
    race_id,
    SUM(Points) as team_points,
    AVG(Position) as team_avg_position,
    MIN(Position) as team_best_position
  FROM race_results
  GROUP BY Year, Round, Circuit, Team, race_id
),

-- Season-to-date cumulative points
team_cumulative_points AS (
  SELECT
    curr.Year,
    curr.Round,
    curr.Circuit,
    curr.Team,
    curr.race_id,
    COALESCE(
      (
        SELECT SUM(hist.team_points)
        FROM team_race_results hist
        WHERE hist.Team = curr.Team
          AND hist.Year = curr.Year
          AND hist.race_id < curr.race_id
      ),
      0
    ) as team_cumulative_points_season
  FROM team_race_results curr
),

-- Team performance history
team_performance_history AS (
  SELECT
    curr.Year,
    curr.Round,
    curr.Circuit,
    curr.Team,
    curr.race_id,
    ARRAY_AGG(
      STRUCT(
        hist.team_points,
        hist.team_avg_position,
        hist.team_best_position,
        hist.race_id
      )
      ORDER BY hist.race_id DESC
      LIMIT 10
    ) as team_history
  FROM (SELECT DISTINCT Year, Round, Circuit, Team, race_id FROM team_race_results) curr
  LEFT JOIN team_race_results hist
    ON hist.Team = curr.Team
    AND hist.race_id < curr.race_id
  GROUP BY curr.Year, curr.Round, curr.Circuit, curr.Team, curr.race_id
),

-- Team reliability (mechanical DNFs)
team_dnf_history AS (
  SELECT
    curr.Year,
    curr.Round,
    curr.Circuit,
    curr.Team,
    curr.race_id,
    ARRAY_AGG(
      STRUCT(
        hist.Status,
        hist.race_id
      )
      ORDER BY hist.race_id DESC
      LIMIT 20
    ) as dnf_history
  FROM (SELECT DISTINCT Year, Round, Circuit, Team, race_id FROM race_results) curr
  LEFT JOIN race_results hist
    ON hist.Team = curr.Team
    AND hist.race_id < curr.race_id
  GROUP BY curr.Year, curr.Round, curr.Circuit, curr.Team, curr.race_id
),

-- Pit stop performance
pit_stop_data AS (
  SELECT
    p.Year,
    p.Round,
    p.Circuit,
    p.Team,
    p.PitDurationSeconds,
    ro.race_id
  FROM f1_predictor.pit_stops_clean p
  INNER JOIN race_order ro
    ON p.Year = ro.Year AND p.Round = ro.Round
  WHERE p.PitDurationSeconds IS NOT NULL
    AND p.PitDurationSeconds BETWEEN 1.5 AND 30  -- Valid pit stops only
),

pit_stop_history AS (
  SELECT
    curr.Year,
    curr.Round,
    curr.Circuit,
    curr.Team,
    curr.race_id,
    ARRAY_AGG(
      STRUCT(
        hist.PitDurationSeconds,
        hist.race_id
      )
      ORDER BY hist.race_id DESC
      LIMIT 10
    ) as pitstop_history
  FROM (SELECT DISTINCT Year, Round, Circuit, Team, race_id FROM race_results) curr
  LEFT JOIN pit_stop_data hist
    ON hist.Team = curr.Team
    AND hist.race_id < curr.race_id
  GROUP BY curr.Year, curr.Round, curr.Circuit, curr.Team, curr.race_id
),

-- Constructor championship standings
constructor_leader_points AS (
  SELECT
    Year,
    race_id,
    MAX(team_cumulative_points_season) as leader_points
  FROM team_cumulative_points
  GROUP BY Year, race_id
),

team_championship_position AS (
  SELECT
    tcp.Year,
    tcp.Round,
    tcp.Circuit,
    tcp.Team,
    tcp.race_id,
    tcp.team_cumulative_points_season,
    clp.leader_points,
    DENSE_RANK() OVER (
      PARTITION BY tcp.Year, tcp.race_id
      ORDER BY tcp.team_cumulative_points_season DESC
    ) as constructor_position
  FROM team_cumulative_points tcp
  LEFT JOIN constructor_leader_points clp
    ON tcp.Year = clp.Year
    AND tcp.race_id = clp.race_id
),

-- Intra-team gap (position difference between teammates)
teammate_gaps AS (
  SELECT
    a.Year,
    a.Round,
    a.Circuit,
    a.Team,
    a.race_id,
    ABS(a.Position - b.Position) as position_gap
  FROM race_results a
  INNER JOIN race_results b
    ON a.Year = b.Year
    AND a.Round = b.Round
    AND a.Team = b.Team
    AND a.Driver != b.Driver
    AND a.race_id = b.race_id
),

teammate_gap_history AS (
  SELECT
    curr.Year,
    curr.Round,
    curr.Circuit,
    curr.Team,
    curr.race_id,
    ARRAY_AGG(
      STRUCT(
        hist.position_gap,
        hist.race_id
      )
      ORDER BY hist.race_id DESC
      LIMIT 10
    ) as gap_history
  FROM (SELECT DISTINCT Year, Round, Circuit, Team, race_id FROM race_results) curr
  LEFT JOIN teammate_gaps hist
    ON hist.Team = curr.Team
    AND hist.race_id < curr.race_id
  GROUP BY curr.Year, curr.Round, curr.Circuit, curr.Team, curr.race_id
),

computed_features AS (
  SELECT
    tph.Year,
    tph.Round,
    tph.Circuit,
    tph.Team,
    
    -- Team points progression
    (
      SELECT AVG(h.team_points)
      FROM UNNEST(ARRAY(SELECT h FROM UNNEST(tph.team_history) h LIMIT 5)) h
    ) as team_points_avg_last_5,
    
    (
      SELECT AVG(h.team_points)
      FROM UNNEST(tph.team_history) h
    ) as team_points_avg_last_10,
    
    -- Team average position
    (
      SELECT AVG(h.team_avg_position)
      FROM UNNEST(ARRAY(SELECT h FROM UNNEST(tph.team_history) h LIMIT 5)) h
    ) as team_avg_position_last_5,
    
    (
      SELECT AVG(h.team_avg_position)
      FROM UNNEST(tph.team_history) h
    ) as team_avg_position_last_10,
    
    -- Best team result
    (
      SELECT MIN(h.team_best_position)
      FROM UNNEST(ARRAY(SELECT h FROM UNNEST(tph.team_history) h LIMIT 5)) h
    ) as team_best_result_last_5,
    
    -- Mechanical DNF rate
    (
      SELECT 
        COUNTIF(
          h.Status IN (
            'Retired', 'Engine', 'Gearbox', 'Hydraulics', 'Electrical',
            'Power Unit', 'Transmission', 'Brakes', 'Suspension',
            'Clutch', 'Exhaust', 'Fuel system', 'Overheating',
            'Wheel', 'Wheel nut', 'Puncture'
          )
        ) / NULLIF(COUNT(*), 0)
      FROM UNNEST(tdh.dnf_history) h
    ) as team_mechanical_dnf_rate_last_20,
    
    -- Pit stop performance
    (
      SELECT AVG(h.PitDurationSeconds)
      FROM UNNEST(psh.pitstop_history) h
    ) as team_avg_pitstop_duration_last_10,
    
    (
      SELECT STDDEV(h.PitDurationSeconds)
      FROM UNNEST(psh.pitstop_history) h
    ) as team_pitstop_consistency,
    
    -- Intra-team gap
    (
      SELECT AVG(h.position_gap)
      FROM UNNEST(tgh.gap_history) h
    ) as team_driver_position_gap_avg,
    
    -- Constructor championship context
    tcp.team_cumulative_points_season,
    tcp.leader_points,
    (tcp.leader_points - tcp.team_cumulative_points_season) as team_points_behind_leader,
    tcp.constructor_position
    
  FROM team_performance_history tph
  LEFT JOIN team_dnf_history tdh
    ON tph.Year = tdh.Year
    AND tph.Round = tdh.Round
    AND tph.Team = tdh.Team
  LEFT JOIN pit_stop_history psh
    ON tph.Year = psh.Year
    AND tph.Round = psh.Round
    AND tph.Team = psh.Team
  LEFT JOIN teammate_gap_history tgh
    ON tph.Year = tgh.Year
    AND tph.Round = tgh.Round
    AND tph.Team = tgh.Team
  LEFT JOIN team_championship_position tcp
    ON tph.Year = tcp.Year
    AND tph.Round = tcp.Round
    AND tph.Team = tcp.Team
)

SELECT
  Year,
  Round,
  Circuit,
  Team,
  
  -- Team points metrics
  COALESCE(team_points_avg_last_5, 0.0) as team_points_avg_last_5,
  COALESCE(team_points_avg_last_10, 0.0) as team_points_avg_last_10,
  
  -- Team position metrics
  COALESCE(team_avg_position_last_5, 15.0) as team_avg_position_last_5,
  COALESCE(team_avg_position_last_10, 15.0) as team_avg_position_last_10,
  COALESCE(team_best_result_last_5, 20.0) as team_best_result_last_5,
  
  -- Reliability
  COALESCE(team_mechanical_dnf_rate_last_20, 0.0) as team_mechanical_dnf_rate_last_20,
  
  -- Pit stops
  COALESCE(team_avg_pitstop_duration_last_10, 2.5) as team_avg_pitstop_duration_last_10,
  COALESCE(team_pitstop_consistency, 0.5) as team_pitstop_consistency,
  
  -- Intra-team
  COALESCE(team_driver_position_gap_avg, 5.0) as team_driver_position_gap_avg,
  
  -- Constructor championship
  COALESCE(team_cumulative_points_season, 0.0) as team_cumulative_points_season,
  COALESCE(team_points_behind_leader, 0.0) as team_points_behind_leader,
  COALESCE(constructor_position, 10) as team_constructor_position

FROM computed_features
ORDER BY Year, Round, Team;