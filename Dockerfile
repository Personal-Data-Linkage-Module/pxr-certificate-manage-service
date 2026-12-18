# Copyright 2022 NEC Corporation
# Released under the MIT license.
# https://opensource.org/licenses/mit-license.php
#

# ビルド用ステージ：開発用の依存を含めて、TypeScript をビルドする
FROM node:24.23.0-bookworm-slim AS build

WORKDIR /usr/src/app

# Install node modules (package-lock.json のとおりに入れる)
COPY package*.json ./
RUN npm ci

# Build production
COPY . ./
RUN npm run build

# 本番用ステージ：本番の依存・ビルド結果・実行時に使うファイルだけを入れる
FROM node:24.23.0-bookworm-slim

WORKDIR /usr/src/app

# OS パッケージを最新にし、実行時に使うコマンド（cron・curl・jq・psql）を入れる
RUN apt-get update && apt-get upgrade -y \
    && apt-get install -y --no-install-recommends cron curl jq postgresql-client \
    && rm -rf /var/lib/apt/lists/*

# Install node modules (本番の依存のみ)
COPY package*.json ./
RUN npm ci --omit=dev

# ビルド結果と、実行時に使うファイル（./config、起動・証明書更新のスクリプト）
COPY --from=build /usr/src/app/dist ./dist
COPY --from=build /usr/src/app/config ./config
COPY --from=build /usr/src/app/starting.sh ./starting.sh
COPY --from=build /usr/src/app/create-certificate.bash ./create-certificate.bash

# Node.js application port binding.
EXPOSE 3013

RUN mkdir ssl
RUN update-rc.d cron defaults
RUN { echo ""; } | crontab -
RUN { crontab -l; echo "*/5 * * * * bash /usr/src/app/create-certificate.bash"; } | crontab -

RUN chmod +x /usr/src/app/starting.sh
CMD [ "/usr/src/app/starting.sh" ]
