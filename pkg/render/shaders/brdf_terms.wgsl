fn environment_terms(roughness: f32, n_dot_v: f32) -> vec2f {
    let alpha = roughness * roughness;
    let lost_top = 0.69338 - 2.28223 * roughness + 2.84123 * roughness * roughness + 0.93645 * n_dot_v;
    let lost_bottom = n_dot_v * n_dot_v * n_dot_v + 0.24509 * alpha * alpha * alpha + 2.87021 * alpha * alpha * n_dot_v - 1.03408 * alpha * n_dot_v * n_dot_v + 0.03229 * alpha * alpha - 0.02771 * alpha * n_dot_v + 0.00764 * n_dot_v * n_dot_v;
    let lost = saturate(alpha * alpha * n_dot_v * lost_top / lost_bottom);
    let away = 1.0 - n_dot_v;
    let away_squared = away * away;
    let edge_top = 0.00002 - 0.00078 * roughness + 0.99343 * n_dot_v + 0.04733 * roughness * roughness - 1.32406 * roughness * n_dot_v + 1.65345 * n_dot_v * n_dot_v;
    let edge_bottom = n_dot_v + 0.04223 * alpha + 3.34481 * alpha * n_dot_v + 0.52240 * n_dot_v * n_dot_v + 0.77273 * alpha * alpha;
    let edge = clamp(away_squared * away_squared * away * edge_top / edge_bottom, 0.0, 1.0 - lost);
    return vec2f(1.0 - lost - edge, edge);
}
