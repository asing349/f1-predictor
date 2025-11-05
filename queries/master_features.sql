-- MASTER FEATURES TABLE
-- Joins all 20 feature tables + creates target variables
-- Result: 168 features + 9 targets = 177 total columns

CREATE OR REPLACE TABLE f1_predictor.master_features AS

SELECT
  -- Base identifiers
  rr.Year,
  rr.Round,
  rr.Circuit,
  rr.Driver,
  rr.Team,
  
  -- ============ DRIVER FORM FEATURES (9) ============
  df.driver_avg_position_last_3,
  df.driver_avg_position_last_5,
  df.driver_avg_position_last_10,
  df.driver_points_last_3,
  df.driver_points_last_5,
  df.driver_points_last_10,
  df.driver_quali_avg_last_3,
  df.driver_quali_avg_last_5,
  df.driver_quali_avg_last_10,

  -- ============ WEIGHTED FORM FEATURES (15) ============
  wf.driver_weighted_avg_position_last_3,
  wf.driver_weighted_avg_position_last_5,
  wf.driver_weighted_avg_position_last_10,
  wf.driver_weighted_points_last_3,
  wf.driver_weighted_points_last_5,
  wf.driver_weighted_points_last_10,
  wf.driver_weighted_quali_last_3,
  wf.driver_weighted_quali_last_5,
  wf.driver_weighted_quali_last_10,
  wf.team_weighted_avg_position_last_5,
  wf.team_weighted_avg_position_last_10,
  wf.team_weighted_points_last_5,
  wf.team_weighted_points_last_10,
  wf.driver_weighted_podiums_last_10,
  wf.driver_weighted_wins_last_10,
  
  -- ============ DRIVER RELIABILITY FEATURES (7) ============
  dr.driver_quali_vs_teammate_delta,
  dr.driver_dnf_rate_last_20,
  dr.driver_mechanical_dnf_rate,
  dr.driver_crash_dnf_rate,
  dr.driver_incident_dnf_rate,
  dr.driver_position_std_dev_last_10,
  dr.driver_points_scoring_rate_last_20,
  
  -- ============ DRIVER CIRCUIT FEATURES (8) ============
  dc.driver_avg_position_this_circuit,
  dc.driver_best_position_this_circuit,
  dc.driver_races_at_this_circuit,
  dc.driver_avg_position_street_circuits,
  dc.driver_avg_position_highspeed_circuits,
  dc.driver_avg_position_technical_circuits,
  dc.driver_recent_street_avg,
  dc.driver_recent_highspeed_avg,
  
  -- ============ DRIVER WEATHER FEATURES (4) ============
  dw.driver_wet_race_avg_position,
  dw.driver_dry_race_avg_position,
  dw.driver_wet_dry_ratio,
  dw.driver_mixed_conditions_avg,
  
  -- ============ DRIVER CHAMPIONSHIP FEATURES (3) ============
  dch.driver_points_behind_leader,
  dch.driver_championship_position,
  dch.races_remaining_in_season,
  
  -- ============ DRIVER MOMENTUM FEATURES (4) ============
  dm.driver_form_trend_slope,
  dm.driver_podiums_last_10,
  dm.driver_wins_last_10,
  dm.driver_beat_teammate_rate_last_10,
  
  -- ============ DRIVER PACE FEATURES (3) ============
  dp.driver_quali_pace_delta_to_pole,
  dp.driver_race_pace_delta_to_fastest,
  dp.driver_weekend_improvement,
  
  -- ============ DRIVER ERRORS/EFFICIENCY FEATURES (3) ============
  de.driver_q1_knockout_rate_last_10,
  de.driver_recent_points_rate,
  de.driver_points_efficiency,
  
  -- ============ DRIVER EXPERIENCE FEATURES (1) ============
  dex.driver_career_race_count,
  
  -- ============ TEAM CONSTRUCTOR FEATURES (12) ============
  tc.team_points_avg_last_5,
  tc.team_points_avg_last_10,
  tc.team_avg_position_last_5,
  tc.team_avg_position_last_10,
  tc.team_best_result_last_5,
  tc.team_mechanical_dnf_rate_last_20,
  tc.team_avg_pitstop_duration_last_10,
  tc.team_pitstop_consistency,
  tc.team_driver_position_gap_avg,
  tc.team_cumulative_points_season,
  tc.team_points_behind_leader,
  tc.team_constructor_position,
  
  -- ============ TIRE DEGRADATION FEATURES (8) ============
  td.driver_avg_tire_life_this_circuit,
  td.driver_tire_deg_rate_per_lap,
  td.circuit_avg_tire_life_soft,
  td.circuit_avg_tire_life_medium,
  td.circuit_avg_tire_life_hard,
  td.team_tire_deg_rate_this_circuit,
  td.circuit_expected_pit_stops,
  td.circuit_tire_deg_severity,
  
  -- ============ CIRCUIT STATIC FEATURES (20) ============
  cs.circuit_length_km,
  cs.circuit_corner_count,
  cs.circuit_lap_count,
  cs.circuit_avg_speed_kmh,
  cs.circuit_max_speed_kmh,
  cs.circuit_elevation_change_m,
  cs.circuit_avg_overtakes_per_race,
  cs.circuit_overtakes_per_lap,
  cs.circuit_overtaking_difficulty,
  cs.circuit_overtaking_ease_score,
  cs.circuit_safety_car_probability,
  cs.circuit_drs_zone_count,
  cs.circuit_is_street,
  cs.circuit_is_highspeed,
  cs.circuit_is_technical,
  cs.circuit_is_power,
  cs.circuit_tire_deg_severity_level,
  cs.circuit_pit_loss_seconds,
  cs.circuit_total_race_distance_km,
  cs.circuit_speed_category,
  
  -- ============ RACE CONTEXT FEATURES (19) ============
  rc.grid_position,
  rc.grid_position_normalized,
  rc.grid_vs_championship_gap,
  rc.driver_points_before_race,
  rc.driver_championship_position_before_race,
  rc.driver_points_behind_leader_before_race,
  rc.max_points_remaining_in_season,
  rc.championship_stakes_level,
  rc.field_grid_std_dev,
  rc.top3_qualifying_spread,
  rc.top10_qualifying_spread,
  rc.field_predictability_score,
  rc.race_number_in_season,
  rc.races_remaining_in_season AS rc_races_remaining,
  rc.season_progress_percentage,
  rc.days_since_last_race,
  rc.race_timing_category,
  rc.circuit_expected_pit_stops_context,
  rc.expected_race_chaos_score,
  
  -- ============ INTERACTION/COMPOSITE FEATURES (16) ============
  ic.weather_circuit_chaos_multiplier,
  ic.form_grid_interaction,
  ic.reliability_race_length_risk,
  ic.weather_performance_weight,
  ic.overtaking_potential_score,
  ic.driver_form_composite_score,
  ic.team_form_composite_score,
  ic.circuit_affinity_composite_score,
  ic.championship_pressure_score,
  ic.grid_advantage_score,
  ic.prediction_confidence_score,
  ic.optimistic_position_estimate,
  ic.pessimistic_position_estimate,
  ic.strategy_risk_score,
  ic.race_finish_probability,
  ic.championship_impact_factor,
  
  -- ============ ADVANCED TEAM FEATURES (9) ============
  atf.team_performance_trend_last_5,
  atf.power_unit_reliability_rate,
  atf.team_avg_position_this_circuit,
  atf.team_podium_rate_this_circuit,
  atf.team_quali_performance_this_circuit,
  atf.team_straight_line_speed,
  atf.team_avg_speed,
  atf.team_development_rate,
  atf.team_budget_tier,
  
  -- ============ ADVANCED TIRE STRATEGY FEATURES (4) ============
  ats.starting_tire_compound,
  ats.tire_age_at_race_start,
  ats.optimal_pit_window_lap,
  ats.driver_tire_management_score,
  
  -- ============ ADVANCED RACE CONTEXT FEATURES (9) ============
  arc.grid_penalty_positions,
  arc.has_grid_penalty,
  arc.sprint_race_position,
  arc.sprint_race_points,
  arc.historical_precedent_position,
  arc.historical_precedent_same_team,
  arc.historical_precedent_field_position,
  arc.championship_battle_intensity,
  arc.must_win_pressure,
  
  -- ============ QUALIFYING PERFORMANCE FEATURES (12) ============
  qp.driver_quali_avg_position_last_10,
  qp.driver_quali_consistency_variance,
  qp.driver_Q3_appearance_rate,
  qp.driver_front_row_rate,
  qp.driver_quali_vs_race_delta,
  qp.driver_race_improvement_rate,
  qp.team_quali_performance_vs_race,
  qp.circuit_quali_position_spread,
  qp.driver_avg_quali_this_circuit,
  qp.driver_best_quali_this_circuit,
  qp.driver_quali_experience_this_circuit,
  qp.driver_quali_wet_vs_dry_delta,
  
  -- ============ FASTEST LAP FEATURES (12) ============
  fl.driver_fastest_lap_rate,
  fl.driver_fastest_lap_count,
  fl.team_fastest_lap_rate,
  fl.driver_best_lap_vs_avg_delta,
  fl.driver_lap_time_consistency,
  fl.circuit_avg_fastest_lap_lap_number,
  fl.circuit_fastest_lap_late_race_indicator,
  fl.driver_late_race_pace_delta,
  fl.circuit_position_volatility,
  fl.driver_has_set_FL_this_circuit,
  fl.driver_FL_count_this_circuit,
  fl.team_fastest_lap_priority_score,
  
  -- ============ TEAMMATE BATTLE FEATURES (5) ============
  tb.teammate_h2h_race_win_rate,
  tb.teammate_h2h_quali_win_rate,
  tb.teammate_avg_race_position_delta,
  tb.teammate_avg_quali_position_delta,
  tb.teammate_quali_race_correlation

FROM f1_predictor.race_results_clean rr

-- Join all feature tables on (Year, Round, Driver)
LEFT JOIN f1_predictor.driver_form_features df
  USING (Year, Round, Driver)
LEFT JOIN f1_predictor.driver_reliability_features dr
  USING (Year, Round, Driver)
LEFT JOIN f1_predictor.driver_circuit_features dc
  USING (Year, Round, Driver)
LEFT JOIN f1_predictor.driver_weather_features dw
  USING (Year, Round, Driver)
LEFT JOIN f1_predictor.driver_championship_features dch
  USING (Year, Round, Driver)
LEFT JOIN f1_predictor.driver_momentum_features dm
  USING (Year, Round, Driver)
LEFT JOIN f1_predictor.driver_pace_features dp
  USING (Year, Round, Driver)
LEFT JOIN f1_predictor.driver_errors_efficiency_features de
  USING (Year, Round, Driver)
LEFT JOIN f1_predictor.driver_experience_features dex
  USING (Year, Round, Driver)
LEFT JOIN f1_predictor.tire_degradation_features td
  USING (Year, Round, Driver)
LEFT JOIN f1_predictor.circuit_static_features cs
  USING (Year, Round, Driver)
LEFT JOIN f1_predictor.race_context_features rc
  USING (Year, Round, Driver)
LEFT JOIN f1_predictor.interaction_composite_features ic
  USING (Year, Round, Driver)
LEFT JOIN f1_predictor.advanced_team_features atf
  USING (Year, Round, Driver)
LEFT JOIN f1_predictor.advanced_tire_strategy_features ats
  USING (Year, Round, Driver)
LEFT JOIN f1_predictor.advanced_race_context_features arc
  USING (Year, Round, Driver)
LEFT JOIN f1_predictor.qualifying_performance_features qp
  USING (Year, Round, Driver)
LEFT JOIN f1_predictor.fastest_lap_features fl
  USING (Year, Round, Driver)
LEFT JOIN f1_predictor.teammate_battle_features tb
  USING (Year, Round, Driver)



-- Special join for team_constructor_features (has Team, not Driver)
LEFT JOIN f1_predictor.team_constructor_features tc
  ON rr.Year = tc.Year 
  AND rr.Round = tc.Round 
  AND rr.Team = tc.Team

LEFT JOIN f1_predictor.weighted_form_features wf
  ON rr.Year = wf.Year 
  AND rr.Round = wf.Round 
  AND rr.Driver = wf.Driver

WHERE rr.SessionType = 'Race'

-- Deduplicate (should be 1 row per driver per race)
QUALIFY ROW_NUMBER() OVER (PARTITION BY Year, Round, Driver ORDER BY Team) = 1

ORDER BY Year, Round, Driver;