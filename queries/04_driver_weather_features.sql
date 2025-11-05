-- Driver Weather Performance Features (Features 25-28)

DROP TABLE IF EXISTS f1_predictor.driver_weather_features;

CREATE TABLE f1_predictor.driver_weather_features AS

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

-- Determine if races were wet or dry based on weather data
race_weather_conditions AS (
  SELECT
    Year,
    Round,
    Circuit,
    SessionType,
    -- Race is wet if any rainfall occurred OR if it was explicitly a wet race
    MAX(CASE WHEN Rainfall = TRUE THEN 1 ELSE 0 END) as had_rainfall
  FROM f1_predictor.weather_clean
  WHERE SessionType = 'Race'
  GROUP BY Year, Round, Circuit, SessionType
),

races_with_weather AS (
  SELECT 
    rr.*,
    COALESCE(rwc.had_rainfall, 0) as is_wet_race
  FROM race_results rr
  LEFT JOIN race_weather_conditions rwc
    ON rr.Year = rwc.Year
    AND rr.Round = rwc.Round
    AND rr.Circuit = rwc.Circuit
),

-- Aggregate weather history for each driver
weather_history_aggregated AS (
  SELECT
    curr.Year,
    curr.Round,
    curr.Circuit,
    curr.Driver,
    curr.race_id,
    -- Wet race history
    ARRAY_AGG(
      IF(hist.is_wet_race = 1, STRUCT(hist.Position, hist.race_id), NULL)
      IGNORE NULLS
      ORDER BY hist.race_id DESC
    ) as wet_race_history,
    -- Dry race history
    ARRAY_AGG(
      IF(hist.is_wet_race = 0, STRUCT(hist.Position, hist.race_id), NULL)
      IGNORE NULLS
      ORDER BY hist.race_id DESC
    ) as dry_race_history
  FROM (SELECT DISTINCT Year, Round, Circuit, Driver, race_id FROM races_with_weather) curr
  LEFT JOIN races_with_weather hist
    ON hist.Driver = curr.Driver
    AND hist.race_id < curr.race_id
  GROUP BY curr.Year, curr.Round, curr.Circuit, curr.Driver, curr.race_id
),

computed_features AS (
  SELECT
    Year,
    Round,
    Circuit,
    Driver,
    
    -- FEATURE 25: Average position in wet races (career)
    (
      SELECT AVG(h.Position)
      FROM UNNEST(wet_race_history) h
    ) as driver_wet_race_avg_position,
    
    -- FEATURE 26: Average position in dry races (career)
    (
      SELECT AVG(h.Position)
      FROM UNNEST(dry_race_history) h
    ) as driver_dry_race_avg_position,
    
    -- Count wet and dry races for ratio calculation
    (
      SELECT COUNT(*)
      FROM UNNEST(wet_race_history) h
    ) as wet_race_count,
    
    (
      SELECT COUNT(*)
      FROM UNNEST(dry_race_history) h
    ) as dry_race_count
    
  FROM weather_history_aggregated
)

SELECT
  Year,
  Round,
  Circuit,
  Driver,
  
  -- Feature 25: Wet race average
  COALESCE(driver_wet_race_avg_position, 15.0) as driver_wet_race_avg_position,
  
  -- Feature 26: Dry race average
  COALESCE(driver_dry_race_avg_position, 15.0) as driver_dry_race_avg_position,
  
  -- FEATURE 27: Wet/Dry ratio (< 1.0 = better in wet, > 1.0 = worse in wet)
  CASE
    WHEN driver_dry_race_avg_position IS NOT NULL AND driver_dry_race_avg_position > 0
    THEN COALESCE(driver_wet_race_avg_position, 15.0) / driver_dry_race_avg_position
    ELSE 1.0  -- No data = assume equal performance
  END as driver_wet_dry_ratio,
  
  -- FEATURE 28: Mixed conditions performance
  -- For now, use average of wet and dry (can be improved with actual mixed race data)
  CASE
    WHEN driver_wet_race_avg_position IS NOT NULL AND driver_dry_race_avg_position IS NOT NULL
    THEN (driver_wet_race_avg_position + driver_dry_race_avg_position) / 2.0
    ELSE 15.0
  END as driver_mixed_conditions_avg

FROM computed_features
ORDER BY Year, Round, Driver;