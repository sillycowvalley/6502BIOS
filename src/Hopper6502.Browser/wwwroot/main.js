// Why this file exists: a browser starts a WebAssembly app from JavaScript, and only JavaScript
// can ask before a tab with unsaved edits is closed. These lines start .NET, which runs the IDE
// (Program.cs); fill the loading screen's bar with the files .NET has received against those it
// has asked for; say why if the IDE could not start; and ask the IDE (BrowserPage.HasUnsavedChanges)
// before the tab is closed or reloaded. Nobody needs to edit this file.
import { dotnet } from './_framework/dotnet.js'

const bar = document.getElementById('bar');
const note = document.getElementById('note');
let shown = 0;

function progress(loaded, total) {
    const part = Math.max(shown, total > 0 ? Math.min(1, loaded / total) : 0);
    shown = part;
    bar.style.width = (100 * part) + '%';
    note.textContent = `Loading the Hopper 6502 IDE… ${Math.floor(100 * part)}%`;
}

try {
    const runtime = await dotnet
        .withModuleConfig({ onDownloadResourceProgress: progress })
        .withApplicationArgumentsFromQuery()
        .create();
    bar.style.width = '100%';
    note.textContent = 'Starting the IDE…';
    const page = (await runtime.getAssemblyExports(runtime.getConfig().mainAssemblyName)).Hopper6502.BrowserPage;
    window.addEventListener('beforeunload', e => {
        if (page.HasUnsavedChanges()) { e.preventDefault(); e.returnValue = ''; }
    });
    await runtime.runMain();
} catch (e) {
    note.textContent = `The IDE could not start: ${e && e.message ? e.message : e}. Reload the page.`;
}
