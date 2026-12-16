# pkg-lock
When developing front-end template projects, you may need to precisely generate lock files for various package managers (`npm`, `pnpm`, `yarn`, or `bun`). This process involves repeatedly deleting the `node_modules` directory; please run an `install` command to recreate the corresponding lock file (`package-lock.json`, `pnpm-lock.yaml`, `bun.lock`, or `yarn.lock`).
