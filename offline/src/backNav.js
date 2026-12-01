/**
 * Android/browser back-button support for the standalone PWA.
 *
 * History layout:
 *   [guard] [base] [layer 1] [layer 2] ...
 * - Opening a modal or switching tab pushes a layer entry.
 * - Back pops a layer and closes the matching UI (modal first, then tab).
 * - Back at base lands on the guard: first press shows a toast, a second
 *   press within EXIT_WINDOW_MS leaves the app.
 * Programmatic closes do not touch history; stale layer entries are skipped
 * automatically on the next back press.
 */

const EXIT_WINDOW_MS = 2000;

let installed = false;
let layers = [];
let lastExitPress = 0;
let handlers = {
    closeTopLayer: (_kind) => false,
    onExitHint: () => {}
};

function readState(event) {
    const state = event && event.state;
    return state && typeof state === 'object' && state.zb ? state : null;
}

function onPopState(event) {
    const state = readState(event);

    if (state && state.zb === 'guard') {
        const now = Date.now();
        if (now - lastExitPress <= EXIT_WINDOW_MS) {
            lastExitPress = 0;
            window.history.back(); // leave the app
            return;
        }
        lastExitPress = now;
        layers = [];
        window.history.pushState({ zb: 'base', d: 0 }, '');
        handlers.onExitHint();
        return;
    }

    // event.state is the entry we landed on; everything above it was removed.
    const remaining = state && Number.isInteger(state.d) ? state.d : Math.max(0, layers.length - 1);
    const removed = layers.splice(remaining);
    const kind = removed.length ? removed[removed.length - 1] : undefined;

    if (handlers.closeTopLayer(kind)) {
        return;
    }
    // Nothing to close: stale entry (UI already closed). Keep unwinding silently.
    if (layers.length > 0) {
        window.history.back();
    }
}

/**
 * Call once when the app screen first shows. Safe to call repeatedly.
 * @param {{ closeTopLayer: (kind?: string) => boolean, onExitHint: () => void }} options
 */
export function initBackNav(options) {
    handlers = { ...handlers, ...options };
    if (installed) return;
    installed = true;
    try {
        window.history.replaceState({ zb: 'guard' }, '');
        window.history.pushState({ zb: 'base', d: 0 }, '');
        layers = [];
        window.addEventListener('popstate', onPopState);
    } catch (error) {
        console.warn('[BackNav] history API unavailable:', error);
    }
}

/** Register a new back-closable layer (modal opened, tab changed). */
export function pushBackLayer(kind) {
    if (!installed) return;
    layers.push(kind);
    try {
        window.history.pushState({ zb: 'layer', kind, d: layers.length }, '');
    } catch (error) {
        layers.pop();
    }
}
