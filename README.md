# Portfolio site

Static site (HTML + CSS + JS, no build step). Open `index.html` in a browser to preview.

## Before publishing
1. Copy your resume PDF to `assets/Manish_DevOps_CV.pdf` (the filename must match the links in `index.html`).
2. In `index.html`, replace `devops-engr` and `manish-0911` with your real profile URLs.

## Deploy on AWS Amplify
1. Push this folder to a GitHub repo.
2. AWS Console → Amplify → **Create new app** → **GitHub** → pick the repo and branch.
3. Amplify detects `amplify.yml`. Click **Save and deploy**.
4. Optional custom domain: Amplify → **Hosting → Custom domains** → add your Route 53 domain (ACM certificate is created automatically).

After that, every `git push` redeploys the site.
