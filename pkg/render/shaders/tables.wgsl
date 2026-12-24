@group(1) @binding(7) var light_tables: texture_2d<f32>;

const AREA_TABLE: f32 = 32.0;
const GLOSS_TABLE: f32 = 64.0;

fn area_table_at(place: vec2f) -> vec2f {
    return (place * (AREA_TABLE - 1.0) + 0.5) / vec2f(AREA_TABLE + GLOSS_TABLE, GLOSS_TABLE);
}

fn gloss_table_at(place: vec2f) -> vec2f {
    return (clamp(place * GLOSS_TABLE, vec2f(0.5), vec2f(GLOSS_TABLE - 0.5)) + vec2f(AREA_TABLE, 0.0)) / vec2f(AREA_TABLE + GLOSS_TABLE, GLOSS_TABLE);
}
