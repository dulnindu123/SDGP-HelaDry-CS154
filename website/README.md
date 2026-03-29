# HelaDry Website

The official website for [heladry.com.lk](https://heladry.com.lk), built with **Vite + React + Tailwind CSS v4**.

## Prerequisites

- **Node.js** v20 or later → [nodejs.org](https://nodejs.org)
- **npm** v10 or later (comes with Node 20)

## Running Locally

```bash
# 1. Navigate to this folder
cd website

# 2. Install dependencies (first time or after pulling changes)
npm install

# 3. Start the dev server
npm run dev
```

The site will be available at **http://localhost:3000**

## Available Commands

| Command | Description |
|---------|-------------|
| `npm run dev` | Start local dev server on port 3000 |
| `npm run build` | Build for production (outputs to `dist/`) |
| `npm run preview` | Preview the production build locally |
| `npm run lint` | Run TypeScript type checks |

## Deployment (heladry.com.lk)

This project is configured for deployment on both **Vercel** and **Netlify**.

### Via Vercel (recommended)
1. Push code to the `main` or `website` branch on GitHub
2. Connect the repo to [vercel.com](https://vercel.com)
3. Vercel auto-detects the `vercel.json` — no extra config needed
4. Point your `heladry.com.lk` domain in Vercel's dashboard

### Via Netlify
1. Push code to GitHub
2. Connect to [netlify.com](https://netlify.com)
3. The `netlify.toml` at the repo root handles all build settings automatically

## Tech Stack

- **Vite 6** — lightning fast build tool
- **React 18** — UI framework
- **Tailwind CSS v4** — utility-first CSS
- **lucide-react 0.453.0** — icons
- **GSAP + Motion** — animations
- **TypeScript** — type safety

## Troubleshooting

**"Port 3000 already in use"** → Another process is using port 3000. Kill it or change the port in `vite.config.ts`.

**"Cannot find module"** → Run `npm install` again to restore dependencies.

**Never run `npm audit fix`** without `--legacy-peer-deps` — use `npm audit` to just review issues.
