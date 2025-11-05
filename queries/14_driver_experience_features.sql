-- Query 14: Driver Experience Features
-- Adds 1 feature: career race count (races in dataset before current race)

CREATE OR REPLACE TABLE f1_predictor.driver_experience_features AS

WITH race_order AS (
  SELECT DISTINCT
    Year,
    Round,
    ROW_NUMBER() OVER (ORDER BY Year, Round) as race_sequence
  FROM f1_predictor.race_results_clean
  WHERE SessionType = 'Race'
),

-- Driver career statistics up to each race (within our 2018-2025 dataset)
driver_career_stats AS (
  SELECT
    rr.Year,
    rr.Round,
    rr.Driver,
    
    -- Career race count (races in dataset BEFORE this one)
    COUNT(DISTINCT CONCAT(rr_prior.Year, '-', rr_prior.Round)) as career_race_count_before
    
  FROM f1_predictor.race_results_clean rr
  INNER JOIN race_order ro
    ON rr.Year = ro.Year AND rr.Round = ro.Round
  LEFT JOIN f1_predictor.race_results_clean rr_prior
    ON rr.Driver = rr_prior.Driver
    AND rr_prior.SessionType = 'Race'
    AND (rr_prior.Year < rr.Year OR 
         (rr_prior.Year = rr.Year AND rr_prior.Round < rr.Round))
  WHERE rr.SessionType = 'Race'
  GROUP BY rr.Year, rr.Round, rr.Driver
)

SELECT
  Year,
  Round,
  Driver,
  
  -- Feature 1: Career race count (within our dataset, before this race)
  COALESCE(career_race_count_before, 0) as driver_career_race_count

FROM driver_career_stats

ORDER BY Year, Round, Driver;