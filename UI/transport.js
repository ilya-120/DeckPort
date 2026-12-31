function transport(direction) {
    // Limit actions to visible player controls. Never read credentials or media URLs.
    const host = location.hostname;
    if(!['music.apple.com','music.yandex.ru','music.yandex.com','soundcloud.com','www.soundcloud.com'].includes(host))return false;
    if(host==='music.apple.com'){
        const kit=window.MusicKit?.getInstance?.();
        if(kit?.nowPlayingItem){
            if(direction===0)kit.isPlaying ? kit.pause() : kit.play();
            else if(direction<0)kit.skipToPreviousItem();
            else kit.skipToNextItem();
            return true;
        }
    }
    const slot = direction === -1 ? 0 : direction === 1 ? 2 : 1;
    const selectors = host === 'music.apple.com'
        ? ['.playback-controls__previous, .playback-controls__prev, [data-testid="previous-button"]',
           '.playback-controls__play, .playback-controls__pause, [data-testid="play-pause-button"]',
           '.playback-controls__next, [data-testid="next-button"]']
        : host.endsWith('soundcloud.com')
        ? ['.skipControl__previous', '.playControl', '.skipControl__next']
        : ['.player-controls__btn_prev, [data-test-id="PREVIOUS_TRACK_BUTTON"], [data-test-id="PREV_TRACK_BUTTON"]',
           '.player-controls__btn_play, .player-controls__btn_pause, [data-test-id="PLAY_BUTTON"], [data-test-id="PAUSE_BUTTON"]',
           '.player-controls__btn_next, [data-test-id="NEXT_TRACK_BUTTON"]'];
    const visible = el => el.getClientRects().length && !el.disabled && el.getAttribute('aria-disabled') !== 'true';
    const scopes = Array.from(document.querySelectorAll('[class*="PlayerBar"], [class*="PlayerControls"], .player-controls, .playControls, .chrome-player__playback-controls, .web-chrome-playback-controls, .playback-controls, [data-test-id="PLAYERBAR"], [data-test-id="PLAYER_BAR"], [aria-label="Плеер"]'));
    const matches = [/^(previous( track| song)?|предыдущ(ий|ая)( трек| песня)?)$/i, /^(play|pause|play or pause|воспроизвести|играть|слушать|продолжить|пауза|приостановить|воспроизведение)$/i, /^(next( track| song)?|следующ(ий|ая)( трек| песня)?)$/i];
    for (const root of scopes) {
        const button = Array.from(root.querySelectorAll(selectors[slot])).find(visible)
            || Array.from(root.querySelectorAll('button,[role="button"]')).find(el => visible(el) && matches[slot].test((el.ariaLabel || el.getAttribute('aria-label') || el.title || '').trim()));
        if (button) { button.click(); return true; }
    }
    if (slot === 1) {
        const playing = Array.from(document.querySelectorAll('audio,video')).find(el => !el.paused);
        if (playing) { playing.pause(); return true; }
    }
    return false;
}
