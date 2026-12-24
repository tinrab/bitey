#import bitey::color_spaces

fn even_light(l: f32, c: f32, way: vec2f) -> vec3f {
    let lab = vec3f(l, c * way);
    let k = vec3f(
        lab.x + 0.3963377774 * lab.y + 0.2158037573 * lab.z,
        lab.x - 0.1055613458 * lab.y - 0.0638541728 * lab.z,
        lab.x - 0.0894841775 * lab.y - 1.2914855480 * lab.z,
    );
    let q = k * k * k;
    return vec3f(
        4.0767416621 * q.x - 3.3077115913 * q.y + 0.2309699292 * q.z,
        -1.2684380046 * q.x + 2.6097574011 * q.y - 0.3413193965 * q.z,
        -0.0041960863 * q.x - 0.7034186147 * q.y + 1.7076147010 * q.z,
    );
}

fn even_least(c: vec3f) -> f32 {
    return min(c.r, min(c.g, c.b));
}

fn even_most(c: vec3f) -> f32 {
    return max(c.r, max(c.g, c.b));
}

fn even_cusp(way: vec2f) -> vec2f {
    var low = 0.0;
    var high = 0.6;
    for (var i = 0; i < 16; i += 1) {
        let s = (low + high) * 0.5;
        if even_least(even_light(1.0, s, way)) >= 0.0 {
            low = s;
        } else {
            high = s;
        }
    }
    let l = pow(1.0 / even_most(even_light(1.0, low, way)), 1.0 / 3.0);
    return vec2f(low, l * low / max(1.0 - l, 0.00001));
}

fn even_reach(l: f32, way: vec2f) -> f32 {
    var low = 0.0;
    var high = 0.5;
    for (var i = 0; i < 16; i += 1) {
        let c = (low + high) * 0.5;
        let made = even_light(l, c, way);
        if even_least(made) >= 0.0 && even_most(made) <= 1.0 {
            low = c;
        } else {
            high = c;
        }
    }
    return low;
}

fn even_color(hue: f32, strength: f32, light: f32) -> vec3f {
    if light <= 0.0 {
        return vec3f(0.0);
    }
    if light >= 1.0 {
        return vec3f(1.0);
    }
    let angle = hue * 6.28318531;
    let way = vec2f(cos(angle), sin(angle));
    let l = (light * light + 0.206 * light) / (1.1708738 * (light + 0.03));
    let most = even_reach(l, way);
    let cusp = even_cusp(way);
    let k = most / max(min(l * cusp.x, (1.0 - l) * cusp.y), 0.00001);
    let a = way.x;
    let b = way.y;
    let ms = 0.11516993 + 1.0 / (7.44778970 + 4.15901240 * b + a * (-2.19557347 + 1.75198401 * b + a * (-2.13704948 - 10.02301043 * b + a * (-4.24894561 + 5.38770819 * b + 4.69891013 * a))));
    let mt = 0.11239642 + 1.0 / (1.61320320 - 0.68124379 * b + a * (0.40370612 + 0.90148123 * b + a * (-0.27087943 + 0.61223990 * b + a * (0.00299215 - 0.45399568 * b - 0.14661872 * a))));
    let near = pow(l * ms, 4.0);
    let far = pow((1.0 - l) * mt, 4.0);
    let middle = 0.9 * k * sqrt(sqrt(1.0 / (1.0 / near + 1.0 / far)));
    let p = l * 0.4;
    let q = (1.0 - l) * 0.8;
    let first = sqrt(1.0 / (1.0 / (p * p) + 1.0 / (q * q)));
    var chroma = 0.0;
    if strength < 0.8 {
        let t = 1.25 * strength;
        let slope = 0.8 * first;
        chroma = t * slope / (1.0 - (1.0 - slope / middle) * t);
    } else {
        let t = (strength - 0.8) * 5.0;
        let slope = 0.3125 * middle * middle / first;
        chroma = middle + t * slope / (1.0 - (1.0 - slope / max(most - middle, 0.00001)) * t);
    }
    return clamp(even_light(l, chroma, way), vec3f(0.0), vec3f(1.0));
}
