/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/

// Цвета по режимам: solid / rainbow / random.
// gradient обрабатывается стопами градиента (бары) или canvas-градиентом (линии).
function colorAt(mode, color1, i, count, hues) {
    switch (mode) {
    case "rainbow":
        return Qt.hsla(i / Math.max(1, count), 0.8, 0.65, 1);
    case "random":
        return Qt.hsla(hues ? (hues[i] ?? 0) : 0, 0.8, 0.65, 1);
    default:
        return color1;
    }
}

function lerp(c1, c2, t) {
    return Qt.rgba(
        c1.r + (c2.r - c1.r) * t,
        c1.g + (c2.g - c1.g) * t,
        c1.b + (c2.b - c1.b) * t,
        c1.a + (c2.a - c1.a) * t);
}

// Случайное блуждание оттенка: соседние бары близки, далёкие — независимы.
// Плавный шаг без психоделики.
function buildHues(count) {
    const hues = [Math.random()];
    const stepMin = 0.04;
    const stepMax = 0.16;
    for (let i = 1; i < count; i++) {
        const step = (stepMin + Math.random() * (stepMax - stepMin))
            * (Math.random() < 0.5 ? -1 : 1);
        hues.push((hues[i - 1] + step + 1) % 1);
    }
    return hues;
}
