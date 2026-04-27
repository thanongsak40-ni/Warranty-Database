/** @type {import('tailwindcss').Config} */
export default {
  content: [
    "./index.html",
    "./src/**/*.{js,ts,jsx,tsx}",
  ],
  theme: {
    extend: {
      keyframes: {
        fadeIn:  { '0%': { opacity: '0' }, '100%': { opacity: '1' } },
        modalIn: {
          '0%':   { opacity: '0', transform: 'scale(0.96) translateY(8px)' },
          '100%': { opacity: '1', transform: 'scale(1) translateY(0)' },
        },
      },
      animation: {
        fadeIn:  'fadeIn 150ms ease-out',
        modalIn: 'modalIn 180ms cubic-bezier(0.16, 1, 0.3, 1)',
      },
      colors: {
        sena: {
          50:  '#E8FAF9',
          100: '#C5F0ED',
          200: '#9BE4DE',
          300: '#6DD5CE',
          400: '#45C8BE',
          500: '#3DBFB4',
          600: '#2FA99E',
          700: '#238D84',
          800: '#1A6B66',
          900: '#0D2220',
          950: '#071412',
        },
      },
    },
  },
  plugins: [],
}
