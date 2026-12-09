/** @type {import('tailwindcss').Config} */
export default {
  darkMode: ['class', '[data-theme="dark"]'],
  content: [
    './scripts/build-site.mjs',
    './site-src/js/**/*.js',
  ],
  theme: {
    extend: {
      colors: {
        canvas: 'var(--bg)',
        'surface-1': 'var(--surface-1)',
        'surface-2': 'var(--surface-2)',
        'surface-3': 'var(--surface-3)',
        line: 'var(--border)',
        'line-strong': 'var(--border-strong)',
        'ring-subtle': 'var(--ring)',
        'ring-strong': 'var(--ring-strong)',
        ink: 'var(--ink)',
        'ink-2': 'var(--ink-2)',
        muted: 'var(--muted)',
        brand: {
          DEFAULT: 'var(--brand)',
          hover: 'var(--brand-hover)',
          ink: 'var(--brand-ink)',
          deep: 'var(--brand-deep)',
          wash: 'var(--brand-wash)',
          border: 'var(--brand-border)',
        },
        ok: {
          DEFAULT: 'var(--ok)',
          ink: 'var(--ok-ink)',
          wash: 'var(--ok-wash)',
          border: 'var(--ok-border)',
        },
        warn: {
          DEFAULT: 'var(--warn)',
          ink: 'var(--warn-ink)',
          wash: 'var(--warn-wash)',
          border: 'var(--warn-border)',
        },
        danger: {
          DEFAULT: 'var(--danger)',
          ink: 'var(--danger-ink)',
          wash: 'var(--danger-wash)',
          border: 'var(--danger-border)',
        },
        glass: {
          DEFAULT: 'var(--glass-bg)',
          hover: 'var(--glass-bg-hover)',
          floating: 'var(--glass-bg-floating)',
          solid: 'var(--glass-bg-solid)',
          header: 'var(--glass-header-bg)',
          scrolled: 'var(--glass-header-scrolled)',
          border: 'var(--glass-border)',
          'border-hover': 'var(--glass-border-hover)',
        },
      },
      fontFamily: {
        display: ['var(--font-display)'],
        sans: ['var(--font-sans)'],
        mono: ['var(--font-mono)'],
      },
      borderRadius: {
        ctrl: 'var(--r-ctrl)',
        card: 'var(--r-card)',
        hero: 'var(--r-hero)',
        pill: 'var(--r-pill)',
      },
      boxShadow: {
        'elev-1': 'var(--elev-1)',
        'elev-2': 'var(--elev-2)',
        glass: 'var(--glass-shadow)',
        'glass-hover': 'var(--glass-shadow-hover)',
        'glass-floating': 'var(--glass-shadow-floating)',
      },
      maxWidth: {
        container: '1200px',
      },
      keyframes: {
        'fade-in': {
          '0%': { opacity: '0' },
          '100%': { opacity: '1' },
        },
        marquee: {
          '0%': { transform: 'translateX(0%)' },
          '100%': { transform: 'translateX(-50%)' },
        },
        'spin-slow': {
          '0%': { transform: 'rotate(0deg)' },
          '100%': { transform: 'rotate(360deg)' },
        },
      },
      animation: {
        'fade-in': 'fade-in 0.2s ease-out both',
        marquee: 'marquee 45s linear infinite',
        'spin-slow': 'spin-slow 1s linear infinite',
      },
    },
  },
  plugins: [],
};
