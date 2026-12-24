#version 440
// Содержимое окна на бумаге (PopLook.st.paper, Cozy Room): серое — светлый текст темы — становится чернилами, тёмное
// (надписи на залитых кнопках) — цветом бумаги, цветное (акцент) темнеет, чтобы читалось на светлом листе.
// Сборка: just shaders-bar

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 ink;
    vec4 paper;
};

layout(binding = 1) uniform sampler2D source;

void main() {
    vec4 t = texture(source, qt_TexCoord0);
    vec3 c = t.a > 0.001 ? t.rgb / t.a : vec3(0.0);
    float hi = max(c.r, max(c.g, c.b)), lo = min(c.r, min(c.g, c.b));
    float sat = hi > 0.001 ? (hi - lo) / hi : 0.0;
    float grey = 1.0 - smoothstep(0.28, 0.5, sat);
    float l = dot(c, vec3(0.299, 0.587, 0.114));
    vec3 o = mix(c * 0.62, mix(paper.rgb, ink.rgb, smoothstep(0.15, 0.75, l)), grey);
    fragColor = vec4(o * t.a, t.a) * qt_Opacity;
}
