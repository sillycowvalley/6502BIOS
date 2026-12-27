// Why this file exists: a page makes sound only through the browser's audio API, which only
// JavaScript reaches. WebSoundOutput.cs sends each tick the samples (16-bit, left and right) of the
// cycles the board has just run, and each piece starts where the last ends, begun a little
// ahead of now to cover a late tick. Run dry, the queue starts again from now; too far ahead, a
// piece is dropped. A browser starts a page's sound only after a key or a click on it, so each
// one resumes it. Nobody needs to edit this file.

let audio = null;
let next = 0;

export function play(pcm, rate) {
    if (!audio) {
        audio = new AudioContext({ sampleRate: rate });
        const wake = () => { if (audio.state !== 'running') audio.resume(); };
        document.addEventListener('keydown', wake, true);
        document.addEventListener('pointerdown', wake, true);
    }
    if (audio.state !== 'running') return;
    const samples = new Int16Array(pcm.slice().buffer);
    const frames = samples.length / 2;
    const buffer = audio.createBuffer(2, frames, rate);
    const left = buffer.getChannelData(0);
    const right = buffer.getChannelData(1);
    for (let i = 0; i < frames; i++) {
        left[i] = samples[2 * i] / 32768;
        right[i] = samples[2 * i + 1] / 32768;
    }
    const now = audio.currentTime;
    if (next < now + 0.01) next = now + 0.04;
    if (next > now + 0.25) return;
    const source = audio.createBufferSource();
    source.buffer = buffer;
    source.connect(audio.destination);
    source.start(next);
    next += buffer.duration;
}
