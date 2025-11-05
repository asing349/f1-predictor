-- Driver Championship Context Features (Features 29-31)

DROP TABLE IF EXISTS f1_predictor.driver_championship_features;

CREATE TABLE f1_predictor.driver_championship_features AS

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
    r.Points,
    ro.race_id
  FROM f1_predictor.race_results_clean r
  INNER JOIN race_order ro
    ON r.Year = ro.Year AND r.Round = ro.Round
  WHERE r.SessionType = 'Race'
    AND r.Points IS NOT NULL
),

-- Calculate cumulative points for each driver up to each race
driver_cumulative_points AS (
  SELECT
    curr.Year,
    curr.Round,
    curr.Circuit,
    curr.Driver,
    curr.race_id,
    -- Sum all points from previous races in the same year
    COALESCE(
      (
        SELECT SUM(hist.Points)
        FROM race_results hist
        WHERE hist.Driver = curr.Driver
          AND hist.Year = curr.Year
          AND hist.race_id < curr.race_id
      ),
      0
    ) as cumulative_points
  FROM (SELECT DISTINCT Year, Round, Circuit, Driver, race_id FROM race_results) curr
),

-- Find championship leader's points at each race
championship_leader_points AS (
  SELECT
    Year,
    race_id,
    MAX(cumulative_points) as leader_points
  FROM driver_cumulative_points
  GROUP BY Year, race_id
),

-- Calculate each driver's position in championship at each race
driver_championship_position AS (
  SELECT
    dcp.Year,
    dcp.Round,
    dcp.Circuit,
    dcp.Driver,
    dcp.race_id,
    dcp.cumulative_points,
    clp.leader_points,
    -- Rank drivers by points within each year/race
    DENSE_RANK() OVER (
      PARTITION BY dcp.Year, dcp.race_id 
      ORDER BY dcp.cumulative_points DESC
    ) as championship_position
  FROM driver_cumulative_points dcp
  LEFT JOIN championship_leader_points clp
    ON dcp.Year = clp.Year
    AND dcp.race_id = clp.race_id
),

-- Count total races per year for "races remaining" calculation
races_per_year AS (
  SELECT
    Year,
    MAX(Round) as total_rounds
  FROM race_order
  GROUP BY Year
),

computed_features AS (
  SELECT
    dcp.Year,
    dcp.Round,
    dcp.Circuit,
    dcp.Driver,
    dcp.cumulative_points,
    dcp.leader_points,
    dcp.championship_position,
    
    -- FEATURE 29: Points behind championship leader
    (dcp.leader_points - dcp.cumulative_points) as driver_points_behind_leader,
    
    -- FEATURE 30: Championship position (1-20)
    dcp.championship_position as driver_championship_position,
    
    -- FEATURE 31: Races remaining in season
    (rpy.total_rounds - dcp.Round) as races_remaining_in_season
    
  FROM driver_championship_position dcp
  LEFT JOIN races_per_year rpy
    ON dcp.Year = rpy.Year
)

SELECT
  Year,
  Round,
  Circuit,
  Driver,
  
  -- Feature 29: Points gap to leader (0 if leading, positive if behind)
  COALESCE(driver_points_behind_leader, 0.0) as driver_points_behind_leader,
  
  -- Feature 30: Championship position
  COALESCE(driver_championship_position, 20) as driver_championship_position,
  
  -- Feature 31: Races remaining
  COALESCE(races_remaining_in_season, 0) as races_remaining_in_season

FROM computed_features
ORDER BY Year, Round, Driver;