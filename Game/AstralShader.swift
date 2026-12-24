import SpriteKit

// The same shader is reused for the menu preview and field. Time is supplied
// from the invocation, so the disc stops when the game is paused.
final class AstralShader {
    private let phase=SKUniform(name:"u_phase",float:0)
    private let shock=SKUniform(name:"u_shock",float:0)
    private lazy var program=SKShader(source:Self.source,uniforms:[phase,shock])

    func apply(_ sprite:SKSpriteNode,time:Double,pulse:Double) {
        phase.floatValue=Float(time)
        shock.floatValue=Float(pulse)
        if sprite.shader !== program {sprite.shader=program}
    }
    static let source="""
    void main() {
        vec2 center = vec2(0.499, 0.496);
        vec2 scale = vec2(2.0, 1.0);
        vec2 q = (v_tex_coord - center) * scale;
        float r = max(length(q), 0.001);
        vec2 n = q / r;
        float t = u_phase;
        float ring = 1.0 - smoothstep(0.012, 0.163, abs(r - 0.262));
        float gas = 1.0 - smoothstep(0.01, 0.139, abs(q.y + 0.054));
        float edge = smoothstep(0.212, 0.232, r);
        float angle = 0.075 * ring * edge * sin(7.0*t + 31.0*r + 4.0*n.y);
        float c = cos(angle);
        float s = sin(angle);
        vec2 lens = vec2(c*q.x-s*q.y, s*q.x+c*q.y);
        lens += n * (0.0038*sin(117.0*r-12.0*t+6.0*n.x) + 0.004*u_shock) * ring * edge;
        lens.x += 0.037 * sin(8.0*t + 14.0*q.x) * gas;
        lens.y += 0.003 * sin(26.0*q.x - t*12.0) * gas;
        vec2 uv = clamp(center + lens/scale,vec2(0.001),vec2(0.999));
        vec3 plate = texture2D(u_texture,uv).rgb;
        float a = t*5.8 - r*34.0;
        vec2 orbit = vec2(cos(a),sin(a));
        float arc = max(dot(n,orbit),0.0);
        float streak = pow(arc,14.0);
        float spark = pow(max(-dot(n,orbit),0.0),22.0);
        float current = 0.5+0.5*sin(q.x*59.0 + 17.0*t + 103.0*q.y);
        float rim = 1.0-smoothstep(0.001,0.018,abs(r-0.217));
        float trail = 1.0-smoothstep(0.001,0.018,abs(r-0.238-0.056*u_shock));
        vec3 color = plate * (0.92 + 0.49*gas*current + ring*(streak+spark) + 0.43*u_shock);
        color += (vec3(0.22,0.76,1.0)*streak + vec3(1.0,0.38,0.12)*spark) * (ring*0.73 + rim);
        color += vec3(0.44,0.69,1.0) * (rim*(0.18+u_shock) + trail*u_shock*0.63);
        float fade = (1.0-smoothstep(0.894,0.99,abs(q.x))) * (1.0-smoothstep(0.44,0.49,abs(q.y)));
        gl_FragColor = vec4(min(color,vec3(1.0)),1.0) * fade * v_color_mix.a;
    }
    """
}
