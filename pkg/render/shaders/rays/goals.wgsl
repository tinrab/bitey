#import bitey::rays::paths
#import bitey::rays::held

fn lamp_goal(p: Pixel, seen: LampSeen) -> f32 {
    let cosine = max(dot(p.normal, seen.toward), 0.0);
    if cosine <= 0.0 {
        return 0.0;
    }
    return luminance_of(seen.light) * (cosine * 0.318309886 + min(shine(p, seen.toward), 8.0) * 0.2);
}

fn bounce_goal(p: Pixel, b: Bounce) -> f32 {
    let gap = b.position - p.position;
    let toward = gap / max(length(gap), 0.0001);
    return luminance_of(b.light) * max(dot(p.normal, toward), 0.0) * 0.318309886;
}
