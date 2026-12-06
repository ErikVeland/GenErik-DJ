const heroPreview = document.querySelector('[data-hero-preview]');
const heroOptions = heroPreview.querySelector('.hero-preview-options');
const heroButtons = heroOptions.querySelectorAll('[data-hero-option]');
const heroViews = heroPreview.querySelectorAll('[data-hero-view]');
const heroVideo = heroPreview.querySelector('video');
const videoOption = heroOptions.querySelector('[data-hero-option="video"]');
const twoDeckOption = heroOptions.querySelector('[data-hero-option="two"]');

function showHeroView(view) {
    for (const button of heroButtons) {
        button.setAttribute('aria-pressed', button.dataset.heroOption === view);
    }
    for (const panel of heroViews) {
        panel.hidden = panel.dataset.heroView !== view;
    }
    if (view === 'video') {
        heroVideo.play().catch(() => {});
    } else {
        heroVideo.pause();
    }
}

for (const button of heroButtons) {
    button.addEventListener('click', () => showHeroView(button.dataset.heroOption));
}
heroVideo.addEventListener('error', () => {
    const wasFocused = document.activeElement === videoOption;
    videoOption.hidden = true;
    if (!heroVideo.hidden) showHeroView('two');
    if (wasFocused) twoDeckOption.focus();
});
heroOptions.hidden = false;
if (!window.matchMedia('(prefers-reduced-motion: reduce)').matches) showHeroView('video');
