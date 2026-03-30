/**
 * HelaDry Main Script (True 1:1 Conversion)
 * Preserves the exact React logic, timings, and interaction patterns.
 */

// 1. Initial State & Configuration
const CONFIG = {
    frameCount: 121,
    getFramePath: (index) => {
        const frameNumber = String(index + 1).padStart(3, '0');
        // Standard asset path
        return `assets/frames/ezgif-frame-${frameNumber}.png`;
    },
    // Matches the 500vh (400% additional) height from React
    pinDuration: 400 
};

// 2. Asset Loader
const loadAssets = () => {
    return new Promise((resolve) => {
        let loaded = 0;
        const images = [];
        const loadingScreen = document.getElementById('loading-screen');
        const loaderBar = document.getElementById('loader-bar');

        // Start CSS transition for bar
        if (loaderBar) {
            setTimeout(() => {
                loaderBar.style.width = '12rem'; // Match the 48/w-48 from React
            }, 100);
        }
        
        for (let i = 0; i < CONFIG.frameCount; i++) {
            const img = new Image();
            img.src = CONFIG.getFramePath(i);
            img.onload = () => {
                loaded++;
                images[i] = img;
                if (loaded === CONFIG.frameCount) {
                    // Match the 2.5s artificial delay from LoadingScreen.tsx
                    setTimeout(() => {
                        loadingScreen.style.opacity = '0';
                        loadingScreen.style.transform = 'translateY(-100px)';
                        setTimeout(() => {
                            loadingScreen.style.display = 'none';
                            resolve(images);
                        }, 800);
                    }, 2500);
                }
            };
        }
    });
};

// 3. Core Interaction Logic
const initApp = (images) => {
    gsap.registerPlugin(ScrollTrigger);

    const canvas = document.getElementById('hero-canvas');
    const ctx = canvas.getContext('2d');
    
    // UI Selectors
    const navbar = document.getElementById('navbar');
    const heroHook = document.getElementById('hero-hook');
    const whiteFlash = document.getElementById('white-flash');
    const heroWelcome = document.getElementById('hero-welcome');
    const progressBarFill = document.getElementById('progress-bar-fill');
    const scrollHint = document.getElementById('scroll-hint');
    const currentYear = document.getElementById('current-year');

    // Sync Year
    if (currentYear) currentYear.innerText = new Date().getFullYear();

    // Canvas Cover Calculation
    const renderFrame = (index) => {
        const img = images[index];
        if (!img) return;

        const canvasRatio = canvas.width / canvas.height;
        const imgRatio = img.width / img.height;
        let dW, dH, dX, dY;

        if (canvasRatio > imgRatio) {
            dW = canvas.width;
            dH = canvas.width / imgRatio;
            dX = 0;
            dY = (canvas.height - dH) / 2;
        } else {
            dW = canvas.height * imgRatio;
            dH = canvas.height;
            dX = (canvas.width - dW) / 2;
            dY = 0;
        }

        ctx.clearRect(0, 0, canvas.width, canvas.height);
        ctx.drawImage(img, dX, dY, dW, dH);
    };

    const resize = () => {
        canvas.width = window.innerWidth;
        canvas.height = window.innerHeight;
        renderFrame(0);
    };
    window.addEventListener('resize', resize);
    resize();

    // Main GSAP Scroll Narrative
    const masterTimeline = gsap.timeline({
        scrollTrigger: {
            trigger: '#hero',
            start: 'top top',
            end: `+=${CONFIG.pinDuration}%`,
            pin: true,
            scrub: 0.1,
            onUpdate: (self) => {
                const progress = self.progress;
                const index = Math.floor(progress * (CONFIG.frameCount - 1));
                renderFrame(index);

                // Progress Bar Update
                if (progressBarFill) progressBarFill.style.width = `${progress * 100}%`;

                // 1. Initial Hook Fade (0.0 -> 0.2)
                if (progress < 0.2) {
                    heroHook.style.opacity = 1 - progress * 5;
                    heroHook.style.transform = `translateY(-${progress * 250}px)`;
                } else {
                    heroHook.style.opacity = 0;
                }

                // 2. Navbar Visibility Threshold (400vh check)
                // Threshold matches current scroll position vs viewport height
                const threshold = CONFIG.pinDuration * window.innerHeight / 100;
                if (window.scrollY > (threshold * 0.9)) {
                    navbar.classList.add('visible');
                    if (window.scrollY > threshold) {
                        navbar.classList.add('scrolled');
                    } else {
                        navbar.classList.remove('scrolled');
                    }
                } else {
                    navbar.classList.remove('visible');
                }

                // 3. White Flash Reveal (progress > 0.75)
                if (progress > 0.75) {
                    whiteFlash.style.opacity = (progress - 0.75) * 4;
                } else {
                    whiteFlash.style.opacity = 0;
                }

                // 4. Welcome Message (progress > 0.85)
                if (progress > 0.85) {
                    const welcomeProg = (progress - 0.85) * 6.66;
                    heroWelcome.style.opacity = Math.min(1, welcomeProg);
                    heroWelcome.style.transform = `translateY(${(1 - progress) * 150}px)`;
                    scrollHint.style.opacity = Math.min(1, welcomeProg);
                } else {
                    heroWelcome.style.opacity = 0;
                    scrollHint.style.opacity = 0;
                }
            }
        }
    });

    // Intersection Observer for Reveal-on-Scroll
    const revealObserver = new IntersectionObserver((entries) => {
        entries.forEach(entry => {
            if (entry.isIntersecting) entry.target.classList.add('active');
        });
    }, { threshold: 0.15 });

    document.querySelectorAll('.reveal').forEach(el => revealObserver.observe(el));
};

// Start bootstrapping
document.addEventListener('DOMContentLoaded', async () => {
    // 1. Initial Reveal Overlay
    const loadingScreen = document.getElementById('loading-screen');
    if (loadingScreen) {
        setTimeout(() => {
            loadingScreen.style.opacity = '0';
            loadingScreen.style.transform = 'translateY(-100px)';
            setTimeout(() => {
                loadingScreen.style.display = 'none';
            }, 800);
        }, 1000); // Faster on subpages or when images already cached
    }

    // 2. Initialize Page-specific Logic
    const canvas = document.getElementById('hero-canvas');
    if (canvas) {
        // Hero Sequence Logic (only for index.html)
        const images = await loadAssets();
        initApp(images);
    } else {
        // Subpage Logic (Team, Mission, etc.)
        const navbar = document.getElementById('navbar');
        if (navbar) {
            navbar.classList.add('visible'); // Always visible on subpages
            navbar.classList.add('scrolled'); // White glassmorphism by default
        }
        
        // Simple Page Loader animation for secondary pages
        const loaderBar = document.getElementById('loader-bar');
        if (loaderBar) loaderBar.style.width = '12rem';
    }

    // 3. Global logic
    const revealObserver = new IntersectionObserver((entries) => {
        entries.forEach(entry => {
            if (entry.isIntersecting) entry.target.classList.add('active');
        });
    }, { threshold: 0.15 });

    document.querySelectorAll('.reveal').forEach(el => revealObserver.observe(el));

    // Dynamic Copyright Year
    const currentYear = document.getElementById('current-year');
    if (currentYear) currentYear.innerText = new Date().getFullYear();
});
