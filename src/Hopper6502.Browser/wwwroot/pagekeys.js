// Why this file exists: Avalonia in the browser keeps every key pressed on the page (it cancels
// the browser's own action), so F5 would not reload and F11 would not go full screen. Only
// JavaScript can see a key before Avalonia does. This listener asks the page's C# (PageKeys.cs,
// BrowserKeys) about each key and, for one the browser should have, keeps it from Avalonia, so
// the browser acts on it. The IDE in the browser and the board page share it. Nobody needs to
// edit this file.

export function watch(passes) {
    window.addEventListener('keydown', e => {
        const modifiers = (e.ctrlKey || e.metaKey ? 1 : 0) | (e.shiftKey ? 2 : 0) | (e.altKey ? 4 : 0);
        if (passes(e.code, modifiers)) e.stopImmediatePropagation();
    }, true);
}
