// Why this file exists: a page drawn by Avalonia in the browser is one canvas, and two things
// only JavaScript can do for it. The IDE in the browser and the board page share this file;
// nobody needs to edit it.
//
// 1. The keys (watch). Avalonia keeps every key pressed on the page (it cancels the browser's
//    own action), so F5 would not reload and F11 would not go full screen. This listener sees a
//    key before Avalonia does, asks the page's C# (PageKeys.cs, BrowserKeys) about it and, for
//    one the browser should have, keeps it from Avalonia, so the browser acts on it.
// 2. The console's marker (mark). TTLSim's video Recorder zooms to the element whose UI
//    Automation id is RecorderConsole; on a canvas there is none. This keeps an empty, see-through
//    element with that id over the console (ConsoleMarker.cs says where): the browser gives
//    Windows' UI Automation an element's id as its AutomationId, and its label as its Name (the
//    Recorder takes either). It takes no clicks or keys.

export function watch(passes) {
    window.addEventListener('keydown', e => {
        const modifiers = (e.ctrlKey || e.metaKey ? 1 : 0) | (e.shiftKey ? 2 : 0) | (e.altKey ? 4 : 0);
        if (passes(e.code, modifiers)) e.stopImmediatePropagation();
    }, true);
}

// Puts the element with this id over a rectangle of the page (CSS pixels); width 0 hides it.
export function mark(id, x, y, width, height) {
    let marker = document.getElementById(id);
    if (!marker) {
        marker = document.createElement('div');
        marker.id = id;
        marker.setAttribute('role', 'img');
        marker.setAttribute('aria-label', id);
        marker.style.cssText = 'position: fixed; pointer-events: none; background: transparent; z-index: 1;';
        document.body.appendChild(marker);
    }
    marker.style.display = width > 0 ? 'block' : 'none';
    marker.style.left = x + 'px';
    marker.style.top = y + 'px';
    marker.style.width = width + 'px';
    marker.style.height = height + 'px';
}
