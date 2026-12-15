// Why this file exists: a browser gives its serial ports (Web Serial, in Chrome and Edge) to
// JavaScript alone. These functions open the real board's USB serial port, keep the bytes it
// sends until .NET takes them, and send .NET's bytes in order. Everything the bytes mean is
// C# (RealBoardPanel, SerialTransfer). Nobody needs to edit this file.

let port = null;
let reader = null;
let writer = null;
let received = [];
let problem = '';
let sending = Promise.resolve();

export function supported() {
    return !!navigator.serial;
}

// Asks which port (the browser's chooser), then opens it at 115200 baud, 8-N-1, RTS/CTS.
// Returns '' when open, 'cancelled' when none was chosen, else the reason.
export async function open(baudRate) {
    try {
        port = await navigator.serial.requestPort();
    } catch (e) {
        return 'cancelled';
    }
    try {
        await port.open({ baudRate: baudRate, dataBits: 8, stopBits: 1, parity: 'none', flowControl: 'hardware', bufferSize: 65536 });
    } catch (e) {
        port = null;
        return e && e.message ? e.message : String(e);
    }
    // DTR on, as the Windows app does. RTS is the driver's with hardware flow control, and some
    // drivers refuse control signals altogether: the port works without them.
    try {
        await port.setSignals({ dataTerminalReady: true });
    } catch (e) {
    }
    received = [];
    problem = '';
    writer = port.writable.getWriter();
    readLoop();
    return '';
}

async function readLoop() {
    try {
        reader = port.readable.getReader();
        for (;;) {
            const { value, done } = await reader.read();
            if (done) break;
            if (value) for (const b of value) received.push(b);
        }
    } catch (e) {
        problem = e && e.message ? e.message : String(e);
    } finally {
        if (reader) reader.releaseLock();
        reader = null;
    }
}

// The bytes the board sent since the last call.
export function take() {
    const bytes = received;
    received = [];
    return bytes;
}

// Why the port stopped working ('' while it works).
export function failure() {
    return problem;
}

export function write(bytes) {
    const data = new Uint8Array(bytes);
    sending = sending.then(() => writer.write(data)).catch(e => { problem = e && e.message ? e.message : String(e); });
}

// A BREAK: the line held at space for 5 ms, at once, ahead of what is queued.
export async function sendBreak() {
    try {
        await port.setSignals({ break: true });
        await new Promise(r => setTimeout(r, 5));
        await port.setSignals({ break: false });
    } catch (e) {
    }
}

export async function close() {
    try {
        if (reader) await reader.cancel();
        if (writer) { await sending; writer.releaseLock(); }
        if (port) await port.close();
    } catch (e) {
    }
    port = null;
    writer = null;
}
