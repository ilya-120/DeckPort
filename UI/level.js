function level(multiplier, base) {
    // Adjust the volume of the existing site player. No network requests,
    // audio capture, URL access, or access to account / authorization data.
    const host = location.hostname;
    const apple = host === 'music.apple.com';
    const yandex = host === 'music.yandex.ru' || host === 'music.yandex.com';
    if (!apple && !yandex && !['soundcloud.com','www.soundcloud.com'].includes(host)) return null;
    const kit = apple ? window.MusicKit?.getInstance?.() : null;
    const meta = navigator.mediaSession?.metadata;
    const clean = s => typeof s === 'string' ? s.slice(0,160) : '';
    const seconds = t => Number.isFinite(t) && t>0 && t<86400 ? Math.round(t*10)/10 : 0;
    const timing = yandex ? document.querySelector('input[type="range"][class*="imecode"],input[type="range"][class*="PlayerbarMeta_slider"],input[aria-label*="таймкод"]') : null;
    const slider = document.querySelector('.chrome-volume input[type="range"], input[type="range"][class*="ChangeVolume_slider"], input[type="range"][aria-label*="громкост"], input[type="range"][aria-label*="Volume"]');
    const playButton = yandex ? document.querySelector('[class*="PlayerControls"] button[aria-label="Воспроизведение"],[class*="PlayerControls"] button[aria-label="Пауза"],[class*="PlayerControls"] button[aria-label="Play"],[class*="PlayerControls"] button[aria-label="Pause"]') : null;
    const info = {
        title:clean(meta?.title || kit?.nowPlayingItem?.attributes?.name),
        artist:clean(meta?.artist || kit?.nowPlayingItem?.attributes?.artistName),
        playing:kit ? Boolean(kit.isPlaying) : playButton ? /^(пауза|pause)$/i.test(playButton.getAttribute('aria-label')) : navigator.mediaSession?.playbackState==='playing',
        duration:seconds(kit?.currentPlaybackDuration ?? Number(timing?.max)),
        position:seconds(kit?.currentPlaybackTime ?? Number(timing?.value)),
        base:-1, supported:false, actual:-1
    };
    let get, set;
    if (kit && Number.isFinite(kit.volume)) {
        get = () => kit.volume;
        set = v => {kit.volume = v};
    } else if (slider && !slider.disabled && Number(slider.max)>0) {
        const max = Number(slider.max);
        get = () => slider.valueAsNumber/max;
        set = v => {
            const write=Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set;
            write.call(slider,String(v*max));
            for (const name of ['input','change']) slider.dispatchEvent(new Event(name,{bubbles:true}));
        };
    } else {
        const audio = document.querySelector('audio');
        if(!audio)return info;
        get = () => audio.volume;
        set = v => {audio.volume = v};
    }
    const before = get();
    if (!Number.isFinite(before)) return info;
    info.base = base < 0 ? Math.max(0,Math.min(1,before)) : base;
    const target = Math.max(0,Math.min(1,info.base*multiplier));
    info.before = before;
    const precision = slider && !kit ? .0051 : .0001;
    if (Math.abs(before-target)>precision || (target===0&&before!==0)) set(target);
    info.actual = get();
    info.supported = Number.isFinite(info.actual) && Math.abs(info.actual-target)<.015;
    return info;
}
