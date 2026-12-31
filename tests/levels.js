// Exercise the same function DeckPort evaluates in a web view, with local fixtures.
const { readFileSync } = require('node:fs');
const { runInNewContext } = require('node:vm');
const assert = require('node:assert/strict');
const script = readFileSync('UI/level.js', 'utf8');

function player(hostname, options = {}) {
    return runInNewContext('(' + script + ')', {
        location: { hostname },
        navigator: {},
        document: { querySelector: () => null },
        ...options
    });
}

const kit = { volume: 0.8, isPlaying: true };
const left = player('music.apple.com', {
    window: { MusicKit: { getInstance: () => kit } }
});
class Range {
    constructor() { this.max = 100; this.valueAsNumber = 60; this.events = []; }
    set value(v) { this.valueAsNumber = Number(v); }
    dispatchEvent(event) { this.events.push(event.type); }
}
const slider = new Range();
const right = player('music.yandex.ru', {
    HTMLInputElement: Range,
    Event: class { constructor(type) { this.type = type; } },
    document: { querySelector: selector => selector.includes('ChangeVolume_slider') ? slider : null }
});

// Store each site's original volume, then fade left, center and right.
const a = left(1, -1), b = right(0, -1);
assert.equal(a.playing, true);
assert.equal(a.base, 0.8);
assert.equal(b.base, 0.6);
assert.equal(b.actual, 0);
assert.deepEqual(slider.events, ['input', 'change']);
for (const [gainA, gainB] of [[1, 0.5], [1, 1], [0.5, 1], [0, 1], [1, 1]]) {
    const l = left(gainA, a.base), r = right(gainB, b.base);
    assert.ok(l.supported && r.supported);
    assert.equal(kit.volume, a.base * gainA);
    assert.equal(slider.valueAsNumber, b.base * gainB * 100);
}
assert.equal(player('soundcloud.com')(1, -1).supported, false);
assert.equal(player('example.org')(1, -1), null);
console.log('Web player level controls OK (simulated)');
