-- Query 20: Teammate Battle Features
-- Adds ~5 features: head-to-head teammate comparison

CREATE OR REPLACE TABLE f1_predictor.teammate_battle_features AS

WITH race_order AS (
  SELECT DISTINCT
    Year,
    Round,
    ROW_NUMBER() OVER (ORDER BY Year, Round) as race_sequence
  FROM f1_predictor.race_results_clean
  WHERE SessionType = 'Race'
),

-- Identify teammates for each driver at each race
teammates AS (
  SELECT
    rr1.Year,
    rr1.Round,
    rr1.Driver,
    rr2.Driver as Teammate
  FROM f1_predictor.race_results_clean rr1
  INNER JOIN f1_predictor.race_results_clean rr2
    ON rr1.Year = rr2.Year
    AND rr1.Round = rr2.Round
    AND rr1.Team = rr2.Team
    AND rr1.Driver != rr2.Driver
    AND rr1.SessionType = 'Race'
    AND rr2.SessionType = 'Race'
  WHERE rr1.SessionType = 'Race'
),

-- Head-to-head race results (who finished ahead)
h2h_race_results AS (
  SELECT
    rr.Year,
    rr.Round,
    rr.Driver,
    tm.Teammate,
    
    -- Count races before this one against current teammate
    COUNT(DISTINCT CONCAT(rr_prior.Year, '-', rr_prior.Round)) as races_together,
    
    -- Count times driver beat teammate in race
    SUM(CASE 
      WHEN rr_prior.Position < tm_prior_result.Position THEN 1
      WHEN rr_prior.Position IS NOT NULL AND tm_prior_result.Position IS NULL THEN 1  -- Teammate DNF
      ELSE 0
    END) as times_beat_teammate_race,
    
    -- Average position delta (negative = driver typically ahead)
    AVG(rr_prior.Position - tm_prior_result.Position) as avg_race_position_delta
    
  FROM f1_predictor.race_results_clean rr
  INNER JOIN teammates tm
    ON rr.Year = tm.Year AND rr.Round = tm.Round AND rr.Driver = tm.Driver
  LEFT JOIN f1_predictor.race_results_clean rr_prior
    ON rr.Driver = rr_prior.Driver
    AND rr_prior.SessionType = 'Race'
    AND rr_prior.Position IS NOT NULL
    AND (rr_prior.Year < rr.Year OR (rr_prior.Year = rr.Year AND rr_prior.Round < rr.Round))
  LEFT JOIN teammates tm_prior
    ON rr_prior.Year = tm_prior.Year
    AND rr_prior.Round = tm_prior.Round
    AND rr_prior.Driver = tm_prior.Driver
    AND tm_prior.Teammate = tm.Teammate  -- Same teammate pairing
  LEFT JOIN f1_predictor.race_results_clean tm_prior_result
    ON tm_prior.Year = tm_prior_result.Year
    AND tm_prior.Round = tm_prior_result.Round
    AND tm_prior.Teammate = tm_prior_result.Driver
    AND tm_prior_result.SessionType = 'Race'
  WHERE rr.SessionType = 'Race'
  GROUP BY rr.Year, rr.Round, rr.Driver, tm.Teammate
),

-- Head-to-head qualifying results
h2h_quali_results AS (
  SELECT
    rr.Year,
    rr.Round,
    rr.Driver,
    tm.Teammate,
    
    -- Count times driver beat teammate in qualifying
    SUM(CASE 
      WHEN rr_quali.Position < tm_quali.Position THEN 1
      ELSE 0
    END) as times_beat_teammate_quali,
    
    -- Average quali position delta
    AVG(rr_quali.Position - tm_quali.Position) as avg_quali_position_delta
    
  FROM f1_predictor.race_results_clean rr
  INNER JOIN teammates tm
    ON rr.Year = tm.Year AND rr.Round = tm.Round AND rr.Driver = tm.Driver
  LEFT JOIN f1_predictor.race_results_clean rr_prior
    ON rr.Driver = rr_prior.Driver
    AND rr_prior.SessionType = 'Race'
    AND (rr_prior.Year < rr.Year OR (rr_prior.Year = rr.Year AND rr_prior.Round < rr.Round))
  LEFT JOIN teammates tm_prior
    ON rr_prior.Year = tm_prior.Year
    AND rr_prior.Round = tm_prior.Round
    AND rr_prior.Driver = tm_prior.Driver
    AND tm_prior.Teammate = tm.Teammate
  LEFT JOIN f1_predictor.race_results_clean rr_quali
    ON rr_prior.Year = rr_quali.Year
    AND rr_prior.Round = rr_quali.Round
    AND rr_prior.Driver = rr_quali.Driver
    AND rr_quali.SessionType = 'Qualifying'
    AND rr_quali.Position IS NOT NULL
  LEFT JOIN f1_predictor.race_results_clean tm_quali
    ON rr_quali.Year = tm_quali.Year
    AND rr_quali.Round = tm_quali.Round
    AND tm_prior.Teammate = tm_quali.Driver
    AND tm_quali.SessionType = 'Qualifying'
    AND tm_quali.Position IS NOT NULL
  WHERE rr.SessionType = 'Race'
  GROUP BY rr.Year, rr.Round, rr.Driver, tm.Teammate
),

-- Driver vs teammate consistency (quali → race correlation)
quali_race_correlation AS (
  SELECT
    rr.Year,
    rr.Round,
    rr.Driver,
    
    -- If beat in quali, do they also beat in race?
    AVG(CASE
      WHEN rr_quali.Position < tm_quali.Position AND rr_race.Position < tm_race.Position THEN 1.0
      WHEN rr_quali.Position > tm_quali.Position AND rr_race.Position > tm_race.Position THEN 1.0
      ELSE 0.0
    END) as quali_race_correlation_with_teammate
    
  FROM f1_predictor.race_results_clean rr
  LEFT JOIN f1_predictor.race_results_clean rr_prior
    ON rr.Driver = rr_prior.Driver
    AND rr_prior.SessionType = 'Race'
    AND (rr_prior.Year < rr.Year OR (rr_prior.Year = rr.Year AND rr_prior.Round < rr.Round))
  LEFT JOIN teammates tm_prior
    ON rr_prior.Year = tm_prior.Year
    AND rr_prior.Round = tm_prior.Round
    AND rr_prior.Driver = tm_prior.Driver
  LEFT JOIN f1_predictor.race_results_clean rr_quali
    ON rr_prior.Year = rr_quali.Year
    AND rr_prior.Round = rr_quali.Round
    AND rr_prior.Driver = rr_quali.Driver
    AND rr_quali.SessionType = 'Qualifying'
  LEFT JOIN f1_predictor.race_results_clean tm_quali
    ON rr_quali.Year = tm_quali.Year
    AND rr_quali.Round = tm_quali.Round
    AND tm_prior.Teammate = tm_quali.Driver
    AND tm_quali.SessionType = 'Qualifying'
  LEFT JOIN f1_predictor.race_results_clean rr_race
    ON rr_prior.Year = rr_race.Year
    AND rr_prior.Round = rr_race.Round
    AND rr_prior.Driver = rr_race.Driver
    AND rr_race.SessionType = 'Race'
  LEFT JOIN f1_predictor.race_results_clean tm_race
    ON rr_race.Year = tm_race.Year
    AND rr_race.Round = tm_race.Round
    AND tm_prior.Teammate = tm_race.Driver
    AND tm_race.SessionType = 'Race'
  WHERE rr.SessionType = 'Race'
  GROUP BY rr.Year, rr.Round, rr.Driver
)

SELECT
  rr.Year,
  rr.Round,
  rr.Driver,
  
  -- Feature 1: Head-to-head race win rate vs current teammate
  COALESCE(
    SAFE_DIVIDE(h2h_race.times_beat_teammate_race, NULLIF(h2h_race.races_together, 0)),
    0.5  -- Default 50% if no history
  ) as teammate_h2h_race_win_rate,
  
  -- Feature 2: Head-to-head quali win rate
  COALESCE(
    SAFE_DIVIDE(h2h_quali.times_beat_teammate_quali, NULLIF(h2h_race.races_together, 0)),
    0.5
  ) as teammate_h2h_quali_win_rate,
  
  -- Feature 3: Average race position delta vs teammate
  -- Negative = driver typically ahead
  COALESCE(h2h_race.avg_race_position_delta, 0.0) as teammate_avg_race_position_delta,
  
  -- Feature 4: Average quali position delta vs teammate
  COALESCE(h2h_quali.avg_quali_position_delta, 0.0) as teammate_avg_quali_position_delta,
  
  -- Feature 5: Quali-race correlation with teammate
  -- High = if beat in quali, likely beat in race (consistency)
  COALESCE(qrc.quali_race_correlation_with_teammate, 0.5) as teammate_quali_race_correlation

FROM f1_predictor.race_results_clean rr
INNER JOIN race_order ro ON rr.Year = ro.Year AND rr.Round = ro.Round
LEFT JOIN teammates tm
  ON rr.Year = tm.Year AND rr.Round = tm.Round AND rr.Driver = tm.Driver
LEFT JOIN h2h_race_results h2h_race
  ON rr.Year = h2h_race.Year AND rr.Round = h2h_race.Round AND rr.Driver = h2h_race.Driver
LEFT JOIN h2h_quali_results h2h_quali
  ON rr.Year = h2h_quali.Year AND rr.Round = h2h_quali.Round AND rr.Driver = h2h_quali.Driver
LEFT JOIN quali_race_correlation qrc
  ON rr.Year = qrc.Year AND rr.Round = qrc.Round AND rr.Driver = qrc.Driver

WHERE rr.SessionType = 'Race'

-- Deduplicate: one row per driver per race
QUALIFY ROW_NUMBER() OVER (PARTITION BY rr.Year, rr.Round, rr.Driver ORDER BY rr.Team) = 1

ORDER BY Year, Round, Driver;