# Security Policy

## About This Project

Dungeon Master Tool is an open-source, offline-first desktop and mobile application. Worlds and characters live in a SQLite database on the device, and the app works fully without an account.

The optional online features run on:

- a **Supabase** project (accounts, online worlds, the marketplace, social features), protected by Postgres row-level security;
- a **Cloudflare Worker** in front of a private **R2** bucket (world, package and marketplace media, and the official content catalog).

## Supported Versions

Security fixes go into the latest release only. Server-side fixes (Supabase, the Worker) reach every user at once.

## Reporting a Vulnerability

If you discover a security issue, please report it privately:

- **Email:** support@dungeon-master-tool.com
- **Subject line:** [SECURITY] Dungeon Master Tool

Please include:

- A description of the vulnerability.
- Steps to reproduce, if applicable.
- The version and platform you tested on.

You can expect an initial response within 7 days. Please do not open a public GitHub issue for security vulnerabilities.

## Scope

**In scope:**

- The Flutter application code in this repository, including file import (`.dmtz`, packages) and content downloaded from the marketplace.
- The Supabase database: migrations, row-level security policies and RPC functions (`supabase/`).
- The Cloudflare Worker (`cloudflare/`) and access to the R2 bucket through it.
- Third-party dependencies used by the application.
- Build and release pipeline (GitHub Actions).

**Out of scope:**

- The project website (static GitHub Pages site).
- Theoretical attacks requiring physical device access.
- Denial of service through traffic volume.

Test only with your own accounts and your own data; do not access or change other users' data.
