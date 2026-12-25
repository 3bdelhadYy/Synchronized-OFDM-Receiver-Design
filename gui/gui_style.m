function st = gui_style()
%GUI_STYLE Return colour-blind-safe palette and shared UI styling helpers.
%   st = gui_style() returns a struct containing Okabe-Ito colours, fonts,
%   and uistyle presets for consistent styling across all GUI tabs.

% Okabe-Ito colour-blind-safe palette (distinguishable under deuteranopia,
% protanopia, and tritanopia).
st = struct();
st.blue       = [0.00, 0.45, 0.70]; % Primary signal, PASS accent
st.skyBlue    = [0.34, 0.71, 0.91]; % Shaded plateau / packet span
st.teal       = [0.00, 0.62, 0.45]; % Estimated / secondary curve
st.orange     = [0.90, 0.62, 0.00]; % Threshold / warning
st.vermilion  = [0.84, 0.37, 0.00]; % FAIL accent / error / upper bound
st.purple     = [0.80, 0.47, 0.65]; % Additional series
st.dark       = [0.14, 0.14, 0.14]; % Reference / true curve / body text
st.muted      = [0.40, 0.40, 0.40]; % Captions and helper text
st.bgLight    = [0.97, 0.98, 0.99];
st.bgPanel    = [1.00, 1.00, 1.00];

% High-contrast table cell tints paired with dark foreground text.
st.passBg     = [0.87, 0.94, 0.99];
st.passFg     = [0.00, 0.28, 0.46];
st.failBg     = [0.99, 0.90, 0.85];
st.failFg     = [0.58, 0.21, 0.00];
st.naBg       = [0.93, 0.93, 0.93];
st.naFg       = [0.30, 0.30, 0.30];
st.warnBg     = [1.00, 0.96, 0.84];
st.warnFg     = [0.48, 0.30, 0.00];

st.seriesColors = [
    st.blue;
    st.vermilion;
    st.teal;
    st.orange;
    st.purple;
    st.skyBlue;
    st.dark;
    [0.55, 0.34, 0.29]
];
st.seriesMarkers = {'o', 's', '^', 'd', 'p', 'h', 'x', '+'};
st.seriesLines   = {'-', '--', '-.', ':', '-', '--', '-.', ':'};

st.fontName = 'Segoe UI';
st.monoFont = 'Consolas';
st.fontSize = 11;

% Reusable table styles.
st.stylePass = uistyle('BackgroundColor', st.passBg, ...
    'FontColor', st.passFg, 'FontWeight', 'bold');
st.styleFail = uistyle('BackgroundColor', st.failBg, ...
    'FontColor', st.failFg, 'FontWeight', 'bold');
st.styleNA   = uistyle('BackgroundColor', st.naBg, ...
    'FontColor', st.naFg);
st.styleWarn = uistyle('BackgroundColor', st.warnBg, ...
    'FontColor', st.warnFg, 'FontWeight', 'bold');
end
