(venv) ajitsingh@Mac-2194 f1-predictor % >....                                                        
  "driver_form_features",
  "driver_reliability_features",
  "driver_circuit_features",
  "driver_weather_features",
  "driver_championship_features",
  "driver_momentum_features",
  "driver_pace_features",
  "driver_errors_efficiency_features",
  "team_constructor_features",
  "tire_degradation_features",
  "circuit_static_features",
  "race_context_features",
  "interaction_composite_features",
  "driver_experience_features",
  "advanced_team_features",
  "advanced_tire_strategy_features",
  "advanced_race_context_features",
  "qualifying_performance_features",
  "fastest_lap_features",
  "teammate_battle_features"
)
ORDER BY table_name, ordinal_position
'
+-----------------------------------+----------------------------------------+-----------+
|            table_name             |              column_name               | data_type |
+-----------------------------------+----------------------------------------+-----------+
| advanced_race_context_features    | Year                                   | INT64     |
| advanced_race_context_features    | Round                                  | INT64     |
| advanced_race_context_features    | Driver                                 | STRING    |
| advanced_race_context_features    | grid_penalty_positions                 | FLOAT64   |
| advanced_race_context_features    | has_grid_penalty                       | INT64     |
| advanced_race_context_features    | sprint_race_position                   | FLOAT64   |
| advanced_race_context_features    | sprint_race_points                     | FLOAT64   |
| advanced_race_context_features    | historical_precedent_position          | FLOAT64   |
| advanced_race_context_features    | historical_precedent_same_team         | FLOAT64   |
| advanced_race_context_features    | historical_precedent_field_position    | FLOAT64   |
| advanced_race_context_features    | championship_battle_intensity          | FLOAT64   |
| advanced_race_context_features    | must_win_pressure                      | INT64     |
| advanced_team_features            | Year                                   | INT64     |
| advanced_team_features            | Round                                  | INT64     |
| advanced_team_features            | Driver                                 | STRING    |
| advanced_team_features            | Team                                   | STRING    |
| advanced_team_features            | team_performance_trend_last_5          | FLOAT64   |
| advanced_team_features            | power_unit_reliability_rate            | FLOAT64   |
| advanced_team_features            | team_avg_position_this_circuit         | FLOAT64   |
| advanced_team_features            | team_podium_rate_this_circuit          | FLOAT64   |
| advanced_team_features            | team_quali_performance_this_circuit    | FLOAT64   |
| advanced_team_features            | team_straight_line_speed               | FLOAT64   |
| advanced_team_features            | team_avg_speed                         | FLOAT64   |
| advanced_team_features            | team_development_rate                  | FLOAT64   |
| advanced_team_features            | team_budget_tier                       | INT64     |
| advanced_tire_strategy_features   | Year                                   | INT64     |
| advanced_tire_strategy_features   | Round                                  | INT64     |
| advanced_tire_strategy_features   | Driver                                 | STRING    |
| advanced_tire_strategy_features   | starting_tire_compound                 | STRING    |
| advanced_tire_strategy_features   | tire_age_at_race_start                 | FLOAT64   |
| advanced_tire_strategy_features   | optimal_pit_window_lap                 | FLOAT64   |
| advanced_tire_strategy_features   | driver_tire_management_score           | FLOAT64   |
| circuit_static_features           | Year                                   | INT64     |
| circuit_static_features           | Round                                  | INT64     |
| circuit_static_features           | Circuit                                | STRING    |
| circuit_static_features           | Driver                                 | STRING    |
| circuit_static_features           | circuit_length_km                      | FLOAT64   |
| circuit_static_features           | circuit_corner_count                   | INT64     |
| circuit_static_features           | circuit_lap_count                      | INT64     |
| circuit_static_features           | circuit_avg_speed_kmh                  | FLOAT64   |
| circuit_static_features           | circuit_max_speed_kmh                  | FLOAT64   |
| circuit_static_features           | circuit_elevation_change_m             | FLOAT64   |
| circuit_static_features           | circuit_avg_overtakes_per_race         | FLOAT64   |
| circuit_static_features           | circuit_overtakes_per_lap              | FLOAT64   |
| circuit_static_features           | circuit_overtaking_difficulty          | INT64     |
| circuit_static_features           | circuit_overtaking_ease_score          | FLOAT64   |
| circuit_static_features           | circuit_safety_car_probability         | FLOAT64   |
| circuit_static_features           | circuit_drs_zone_count                 | INT64     |
| circuit_static_features           | circuit_is_street                      | INT64     |
| circuit_static_features           | circuit_is_highspeed                   | INT64     |
| circuit_static_features           | circuit_is_technical                   | INT64     |
| circuit_static_features           | circuit_is_power                       | INT64     |
| circuit_static_features           | circuit_tire_deg_severity_level        | INT64     |
| circuit_static_features           | circuit_pit_loss_seconds               | FLOAT64   |
| circuit_static_features           | circuit_total_race_distance_km         | FLOAT64   |
| circuit_static_features           | circuit_speed_category                 | INT64     |
| driver_championship_features      | Year                                   | INT64     |
| driver_championship_features      | Round                                  | INT64     |
| driver_championship_features      | Circuit                                | STRING    |
| driver_championship_features      | Driver                                 | STRING    |
| driver_championship_features      | driver_points_behind_leader            | FLOAT64   |
| driver_championship_features      | driver_championship_position           | INT64     |
| driver_championship_features      | races_remaining_in_season              | INT64     |
| driver_circuit_features           | Year                                   | INT64     |
| driver_circuit_features           | Round                                  | INT64     |
| driver_circuit_features           | Circuit                                | STRING    |
| driver_circuit_features           | Driver                                 | STRING    |
| driver_circuit_features           | driver_avg_position_this_circuit       | FLOAT64   |
| driver_circuit_features           | driver_best_position_this_circuit      | FLOAT64   |
| driver_circuit_features           | driver_races_at_this_circuit           | INT64     |
| driver_circuit_features           | driver_avg_position_street_circuits    | FLOAT64   |
| driver_circuit_features           | driver_avg_position_highspeed_circuits | FLOAT64   |
| driver_circuit_features           | driver_avg_position_technical_circuits | FLOAT64   |
| driver_circuit_features           | driver_recent_street_avg               | FLOAT64   |
| driver_circuit_features           | driver_recent_highspeed_avg            | FLOAT64   |
| driver_errors_efficiency_features | Year                                   | INT64     |
| driver_errors_efficiency_features | Round                                  | INT64     |
| driver_errors_efficiency_features | Circuit                                | STRING    |
| driver_errors_efficiency_features | Driver                                 | STRING    |
| driver_errors_efficiency_features | driver_q1_knockout_rate_last_10        | FLOAT64   |
| driver_errors_efficiency_features | driver_recent_points_rate              | FLOAT64   |
| driver_errors_efficiency_features | driver_points_efficiency               | FLOAT64   |
| driver_experience_features        | Year                                   | INT64     |
| driver_experience_features        | Round                                  | INT64     |
| driver_experience_features        | Driver                                 | STRING    |
| driver_experience_features        | driver_career_race_count               | INT64     |
| driver_form_features              | Year                                   | INT64     |
| driver_form_features              | Round                                  | INT64     |
| driver_form_features              | Circuit                                | STRING    |
| driver_form_features              | Driver                                 | STRING    |
| driver_form_features              | driver_avg_position_last_3             | FLOAT64   |
| driver_form_features              | driver_avg_position_last_5             | FLOAT64   |
| driver_form_features              | driver_avg_position_last_10            | FLOAT64   |
| driver_form_features              | driver_points_last_3                   | FLOAT64   |
| driver_form_features              | driver_points_last_5                   | FLOAT64   |
| driver_form_features              | driver_points_last_10                  | FLOAT64   |
| driver_form_features              | driver_quali_avg_last_3                | FLOAT64   |
| driver_form_features              | driver_quali_avg_last_5                | FLOAT64   |
| driver_form_features              | driver_quali_avg_last_10               | FLOAT64   |
| driver_momentum_features          | Year                                   | INT64     |
+-----------------------------------+----------------------------------------+-----------+
(venv) ajitsingh@Mac-2194 f1-predictor % bq query --use_legacy_sql=false '
SELECT table_name, column_name
FROM f1_predictor.INFORMATION_SCHEMA.COLUMNS
WHERE table_name IN (
  "driver_momentum_features",
  "driver_pace_features",
  "driver_reliability_features",
  "driver_weather_features",
  "fastest_lap_features",
  "interaction_composite_features",
  "qualifying_performance_features",
  "race_context_features",
  "team_constructor_features",
  "teammate_battle_features",
  "tire_degradation_features"
)
ORDER BY table_name, ordinal_position
'
+---------------------------------+------------------------------------------+
|           table_name            |               column_name                |
+---------------------------------+------------------------------------------+
| driver_momentum_features        | Year                                     |
| driver_momentum_features        | Round                                    |
| driver_momentum_features        | Circuit                                  |
| driver_momentum_features        | Driver                                   |
| driver_momentum_features        | driver_form_trend_slope                  |
| driver_momentum_features        | driver_podiums_last_10                   |
| driver_momentum_features        | driver_wins_last_10                      |
| driver_momentum_features        | driver_beat_teammate_rate_last_10        |
| driver_pace_features            | Year                                     |
| driver_pace_features            | Round                                    |
| driver_pace_features            | Circuit                                  |
| driver_pace_features            | Driver                                   |
| driver_pace_features            | driver_quali_pace_delta_to_pole          |
| driver_pace_features            | driver_race_pace_delta_to_fastest        |
| driver_pace_features            | driver_weekend_improvement               |
| driver_reliability_features     | Year                                     |
| driver_reliability_features     | Round                                    |
| driver_reliability_features     | Circuit                                  |
| driver_reliability_features     | Driver                                   |
| driver_reliability_features     | driver_quali_vs_teammate_delta           |
| driver_reliability_features     | driver_dnf_rate_last_20                  |
| driver_reliability_features     | driver_mechanical_dnf_rate               |
| driver_reliability_features     | driver_crash_dnf_rate                    |
| driver_reliability_features     | driver_incident_dnf_rate                 |
| driver_reliability_features     | driver_position_std_dev_last_10          |
| driver_reliability_features     | driver_points_scoring_rate_last_20       |
| driver_weather_features         | Year                                     |
| driver_weather_features         | Round                                    |
| driver_weather_features         | Circuit                                  |
| driver_weather_features         | Driver                                   |
| driver_weather_features         | driver_wet_race_avg_position             |
| driver_weather_features         | driver_dry_race_avg_position             |
| driver_weather_features         | driver_wet_dry_ratio                     |
| driver_weather_features         | driver_mixed_conditions_avg              |
| fastest_lap_features            | Year                                     |
| fastest_lap_features            | Round                                    |
| fastest_lap_features            | Driver                                   |
| fastest_lap_features            | driver_fastest_lap_rate                  |
| fastest_lap_features            | driver_fastest_lap_count                 |
| fastest_lap_features            | team_fastest_lap_rate                    |
| fastest_lap_features            | driver_best_lap_vs_avg_delta             |
| fastest_lap_features            | driver_lap_time_consistency              |
| fastest_lap_features            | circuit_avg_fastest_lap_lap_number       |
| fastest_lap_features            | circuit_fastest_lap_late_race_indicator  |
| fastest_lap_features            | driver_late_race_pace_delta              |
| fastest_lap_features            | circuit_position_volatility              |
| fastest_lap_features            | driver_has_set_FL_this_circuit           |
| fastest_lap_features            | driver_FL_count_this_circuit             |
| fastest_lap_features            | team_fastest_lap_priority_score          |
| interaction_composite_features  | Year                                     |
| interaction_composite_features  | Round                                    |
| interaction_composite_features  | Circuit                                  |
| interaction_composite_features  | Driver                                   |
| interaction_composite_features  | weather_circuit_chaos_multiplier         |
| interaction_composite_features  | form_grid_interaction                    |
| interaction_composite_features  | reliability_race_length_risk             |
| interaction_composite_features  | weather_performance_weight               |
| interaction_composite_features  | overtaking_potential_score               |
| interaction_composite_features  | driver_form_composite_score              |
| interaction_composite_features  | team_form_composite_score                |
| interaction_composite_features  | circuit_affinity_composite_score         |
| interaction_composite_features  | championship_pressure_score              |
| interaction_composite_features  | grid_advantage_score                     |
| interaction_composite_features  | prediction_confidence_score              |
| interaction_composite_features  | optimistic_position_estimate             |
| interaction_composite_features  | pessimistic_position_estimate            |
| interaction_composite_features  | strategy_risk_score                      |
| interaction_composite_features  | race_finish_probability                  |
| interaction_composite_features  | championship_impact_factor               |
| qualifying_performance_features | Year                                     |
| qualifying_performance_features | Round                                    |
| qualifying_performance_features | Driver                                   |
| qualifying_performance_features | driver_quali_avg_position_last_10        |
| qualifying_performance_features | driver_quali_consistency_variance        |
| qualifying_performance_features | driver_Q3_appearance_rate                |
| qualifying_performance_features | driver_front_row_rate                    |
| qualifying_performance_features | driver_quali_vs_race_delta               |
| qualifying_performance_features | driver_race_improvement_rate             |
| qualifying_performance_features | team_quali_performance_vs_race           |
| qualifying_performance_features | circuit_quali_position_spread            |
| qualifying_performance_features | driver_avg_quali_this_circuit            |
| qualifying_performance_features | driver_best_quali_this_circuit           |
| qualifying_performance_features | driver_quali_experience_this_circuit     |
| qualifying_performance_features | driver_quali_wet_vs_dry_delta            |
| race_context_features           | Year                                     |
| race_context_features           | Round                                    |
| race_context_features           | Circuit                                  |
| race_context_features           | Driver                                   |
| race_context_features           | grid_position                            |
| race_context_features           | grid_position_normalized                 |
| race_context_features           | grid_vs_championship_gap                 |
| race_context_features           | driver_points_before_race                |
| race_context_features           | driver_championship_position_before_race |
| race_context_features           | driver_points_behind_leader_before_race  |
| race_context_features           | max_points_remaining_in_season           |
| race_context_features           | championship_stakes_level                |
| race_context_features           | field_grid_std_dev                       |
| race_context_features           | top3_qualifying_spread                   |
| race_context_features           | top10_qualifying_spread                  |
| race_context_features           | field_predictability_score               |
+---------------------------------+------------------------------------------+
(venv) ajitsingh@Mac-2194 f1-predictor % bq query --use_legacy_sql=false '
SELECT table_name, column_name
FROM f1_predictor.INFORMATION_SCHEMA.COLUMNS
WHERE table_name IN (
  "race_context_features",
  "team_constructor_features",
  "teammate_battle_features",
  "tire_degradation_features"
)
ORDER BY table_name, ordinal_position
'
+---------------------------+------------------------------------------+
|        table_name         |               column_name                |
+---------------------------+------------------------------------------+
| race_context_features     | Year                                     |
| race_context_features     | Round                                    |
| race_context_features     | Circuit                                  |
| race_context_features     | Driver                                   |
| race_context_features     | grid_position                            |
| race_context_features     | grid_position_normalized                 |
| race_context_features     | grid_vs_championship_gap                 |
| race_context_features     | driver_points_before_race                |
| race_context_features     | driver_championship_position_before_race |
| race_context_features     | driver_points_behind_leader_before_race  |
| race_context_features     | max_points_remaining_in_season           |
| race_context_features     | championship_stakes_level                |
| race_context_features     | field_grid_std_dev                       |
| race_context_features     | top3_qualifying_spread                   |
| race_context_features     | top10_qualifying_spread                  |
| race_context_features     | field_predictability_score               |
| race_context_features     | race_number_in_season                    |
| race_context_features     | races_remaining_in_season                |
| race_context_features     | season_progress_percentage               |
| race_context_features     | days_since_last_race                     |
| race_context_features     | race_timing_category                     |
| race_context_features     | circuit_expected_pit_stops_context       |
| race_context_features     | expected_race_chaos_score                |
| team_constructor_features | Year                                     |
| team_constructor_features | Round                                    |
| team_constructor_features | Circuit                                  |
| team_constructor_features | Team                                     |
| team_constructor_features | team_points_avg_last_5                   |
| team_constructor_features | team_points_avg_last_10                  |
| team_constructor_features | team_avg_position_last_5                 |
| team_constructor_features | team_avg_position_last_10                |
| team_constructor_features | team_best_result_last_5                  |
| team_constructor_features | team_mechanical_dnf_rate_last_20         |
| team_constructor_features | team_avg_pitstop_duration_last_10        |
| team_constructor_features | team_pitstop_consistency                 |
| team_constructor_features | team_driver_position_gap_avg             |
| team_constructor_features | team_cumulative_points_season            |
| team_constructor_features | team_points_behind_leader                |
| team_constructor_features | team_constructor_position                |
| teammate_battle_features  | Year                                     |
| teammate_battle_features  | Round                                    |
| teammate_battle_features  | Driver                                   |
| teammate_battle_features  | teammate_h2h_race_win_rate               |
| teammate_battle_features  | teammate_h2h_quali_win_rate              |
| teammate_battle_features  | teammate_avg_race_position_delta         |
| teammate_battle_features  | teammate_avg_quali_position_delta        |
| teammate_battle_features  | teammate_quali_race_correlation          |
| tire_degradation_features | Year                                     |
| tire_degradation_features | Round                                    |
| tire_degradation_features | Circuit                                  |
| tire_degradation_features | Driver                                   |
| tire_degradation_features | driver_avg_tire_life_this_circuit        |
| tire_degradation_features | driver_tire_deg_rate_per_lap             |
| tire_degradation_features | circuit_avg_tire_life_soft               |
| tire_degradation_features | circuit_avg_tire_life_medium             |
| tire_degradation_features | circuit_avg_tire_life_hard               |
| tire_degradation_features | team_tire_deg_rate_this_circuit          |
| tire_degradation_features | circuit_expected_pit_stops               |
| tire_degradation_features | circuit_tire_deg_severity                |
+---------------------------+------------------------------------------+