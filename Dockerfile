FROM node:25-bookworm-slim AS frontend
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY tsconfig.json vite.config.js ./
COPY frontend ./frontend
RUN npm run build

FROM ruby:4.0.10-slim-bookworm AS gems
WORKDIR /app
ARG BUNDLE_WITHOUT=development:test
ENV BUNDLE_DEPLOYMENT=1 BUNDLE_PATH=/usr/local/bundle BUNDLE_WITHOUT=${BUNDLE_WITHOUT}
RUN apt-get update && apt-get install -y --no-install-recommends build-essential libpq-dev libyaml-dev pkg-config \
  && rm -rf /var/lib/apt/lists/*
COPY Gemfile Gemfile.lock ./
RUN bundle install && rm -rf /usr/local/bundle/ruby/*/cache

FROM ruby:4.0.10-slim-bookworm
WORKDIR /app
ARG BUNDLE_WITHOUT=development:test
ENV BUNDLE_DEPLOYMENT=1 BUNDLE_PATH=/usr/local/bundle BUNDLE_WITHOUT=${BUNDLE_WITHOUT}
RUN apt-get update && apt-get install -y --no-install-recommends libpq5 ca-certificates \
  && rm -rf /var/lib/apt/lists/* \
  && groupadd -g 10001 readout && useradd --no-log-init -u 10001 -g readout -d /app readout
COPY --from=gems /usr/local/bundle /usr/local/bundle
COPY --chown=readout:readout . .
COPY --from=frontend --chown=readout:readout /app/public/assets /app/public/assets
RUN mkdir -p tmp/pids log coverage && chown -R readout:readout tmp log coverage
USER readout
EXPOSE 3000
CMD ["bundle", "exec", "puma", "-b", "tcp://0.0.0.0:3000"]
