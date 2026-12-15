// The stylesheet of GNOME's top bar for a bar style of the desktop. No GNOME imports, so the tests run it with gjs
// alone (scripts/tests/test_gnome_bar.py).
const STYLES = ['shade', 'floating', 'pills', 'transparent'];
const CLASS = 'desktop-bar';

// A colour as Qt writes it (#aarrggbb or #rrggbb) as CSS, its alpha multiplied by opacity; null when it is not one.
export function rgba(value, opacity = 1) {
    const hex = String(value ?? '').replace(/^#/, '');
    if (!/^([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(hex))
        return null;
    const alpha = hex.length === 8 ? parseInt(hex.slice(0, 2), 16) / 255 : 1;
    const [r, g, b] = (hex.length === 8 ? hex.slice(2) : hex).match(/../g).map(part => parseInt(part, 16));
    return `rgba(${r}, ${g}, ${b}, ${Number((alpha * opacity).toFixed(3))})`;
}

// The stylesheet for a theme (quickshell.json, parsed). Floating and pills: the panel box takes the screen margin
// (gapsOut) as padding, so the bar sits away from the edges and reserves it, as the Hyprland bar does, and on the
// theme's surface the text takes the theme's colour. Shaded: the bar gradient; transparent: none, with a halo.
export function stylesheet(theme) {
    const style = STYLES.includes(theme?.barStyle) ? theme.barStyle : 'shade';
    const color = (key, fallback, opacity) => rgba(theme?.[key], opacity) ?? fallback;
    const number = (key, fallback) => Number.isFinite(Number(theme?.[key])) ? Number(theme[key]) : fallback;
    // The bar's corners: Theme.corner(14) of the shell, 14 at the default rounding of 16.
    const radius = Math.round(14 * Math.max(0, number('rounding', 16)) / 16);
    const inset = Math.max(0, Math.round(number('gapsOut', 4)));
    const panel = `#panel.${CLASS}`;
    const rules = [];
    if (style === 'shade') {
        rules.push(`${panel} { background-color: transparent; background-gradient-direction: vertical; ` +
            `background-gradient-start: ${color('barShadeTop', 'rgba(0, 0, 0, 0.333)')}; ` +
            `background-gradient-end: ${color('barShadeBottom', 'rgba(0, 0, 0, 0.267)')}; }`);
    } else if (style === 'transparent') {
        rules.push(`${panel} { background-color: transparent; }`);
        rules.push(`${panel} .panel-button { text-shadow: 0 0 4px rgba(0, 0, 0, 0.6); icon-shadow: 0 0 4px rgba(0, 0, 0, 0.6); }`);
    } else {
        const text = color('text', '#f0f0f2');
        const surface = `background-color: ${color('surface', 'rgba(25, 26, 29, 0.851)')}; ` +
            `border: 1px solid ${color('stroke', 'rgba(255, 255, 255, 0.157)')}; border-radius: ${radius}px;`;
        rules.push(`#panelBox.${CLASS} { padding: ${inset}px ${inset}px 0 ${inset}px; }`);
        if (style === 'floating') {
            rules.push(`${panel} { ${surface} }`);
        } else {
            rules.push(`${panel} { background-color: transparent; }`);
            rules.push(`${panel} #panelLeft, ${panel} #panelCenter, ${panel} #panelRight { ${surface} padding: 0 2px; }`);
        }
        rules.push(`${panel} .panel-button { color: ${text}; }`);
        rules.push(`${panel} .panel-button:focus, ${panel} .panel-button:hover { box-shadow: inset 0 0 0 100px ${color('text', 'rgba(255, 255, 255, 0.17)', 0.17)}; }`);
        rules.push(`${panel} .panel-button:active, ${panel} .panel-button:checked { box-shadow: inset 0 0 0 100px ${color('text', 'rgba(255, 255, 255, 0.28)', 0.28)}; }`);
        rules.push(`${panel} .panel-button#panelActivities .workspace-dot { background-color: ${text}; }`);
    }
    return `${rules.join('\n')}\n`;
}
