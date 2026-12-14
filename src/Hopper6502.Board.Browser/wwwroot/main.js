// Why this file exists: a browser starts a WebAssembly app from JavaScript. These lines start
// .NET, which runs the board page (Program.cs); fill the loading screen's bar with the files
// .NET has received against those it has asked for; and say why if the page could not start.
// Nobody needs to edit this file.
import { dotnet } from './_framework/dotnet.js'

const bar = document.getElementById('bar');
const note = document.getElementById('note');
let shown = 0;

function progress(loaded, total) {
    const part = Math.max(shown, total > 0 ? Math.min(1, loaded / total) : 0);
    shown = part;
    bar.style.width = (100 * part) + '%';
    note.textContent = `Loading the Hopper 6502 SBC… ${Math.floor(100 * part)}%`;
}

try {
    const runtime = await dotnet
        .withModuleConfig({ onDownloadResourceProgress: progress })
        .withApplicationArgumentsFromQuery()
        .create();
    bar.style.width = '100%';
    note.textContent = 'Starting the board…';
    await runtime.runMain();
} catch (e) {
    note.textContent = `The board could not start: ${e && e.message ? e.message : e}. Reload the page.`;
}
