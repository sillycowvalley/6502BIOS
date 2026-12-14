// Why this file exists: the emulated CompactFlash card (32 MB) and the v3 flash are too big for
// local storage, and only JavaScript can reach the browser's IndexedDB, which holds them. These
// few functions keep bytes under a name and give them back; what the bytes are (only the card's
// sectors in use) is decided in C# (BrowserFileStore.cs). Nobody needs to edit this file.
// The IDE keeps its images in the database 'hopper6502'; the board page (src/Hopper6502.Board.Browser,
// which shares this file) in one of its own, named with use() before anything else.

let opened = null;
let taken = null;
let databaseName = 'hopper6502';

export function use(name) {
    databaseName = name;
}

function database() {
    if (!opened) {
        opened = new Promise((resolve, reject) => {
            const request = indexedDB.open(databaseName, 1);
            request.onupgradeneeded = () => request.result.createObjectStore('images');
            request.onsuccess = () => resolve(request.result);
            request.onerror = () => reject(request.error);
        });
    }
    return opened;
}

function run(mode, work) {
    return database().then(db => new Promise((resolve, reject) => {
        const transaction = db.transaction('images', mode);
        const request = work(transaction.objectStore('images'));
        transaction.oncomplete = () => resolve(request.result);
        transaction.onerror = () => reject(transaction.error);
    }));
}

// The names kept, one per line.
export async function names() {
    const keys = await run('readonly', store => store.getAllKeys());
    return keys.join('\n');
}

// Reads the bytes under a name; their length (-1 when there are none), then take() hands them over.
export async function load(name) {
    const bytes = await run('readonly', store => store.get(name));
    taken = bytes ? new Uint8Array(bytes) : null;
    return taken ? taken.length : -1;
}

export function take() {
    const bytes = taken;
    taken = null;
    return bytes ? Array.from(bytes) : [];
}

// bytes: a view of .NET's memory, copied (slice) before .NET may move it.
export async function save(name, bytes) {
    const copy = bytes.slice();
    await run('readwrite', store => store.put(copy, name));
}

export async function remove(name) {
    await run('readwrite', store => store.delete(name));
}
