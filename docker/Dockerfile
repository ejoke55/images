# =============================================================================
# Endless Travel Plans - Staging Environment
# Enterprise-Grade Multi-Stage Docker Build
# Target: https://test.endlesstravelplans.com
# =============================================================================

# Stage 1: Base image with common dependencies
FROM node:20-alpine AS base

# Set environment variables
ENV NODE_ENV=staging
ENV PNPM_HOME="/pnpm"
ENV PATH="$PNPM_HOME:$PATH"

# Install pnpm and essential packages
RUN corepack enable && \
    apk add --no-cache \
    curl \
    wget \
    git \
    openssh-client \
    ca-certificates \
    tzdata \
    && rm -rf /var/cache/apk/*

# Set timezone
ENV TZ=UTC

WORKDIR /app

# Stage 2: Dependencies installation
FROM base AS deps

# Copy package files
COPY package*.json pnpm-lock.yaml* ./

# Install all dependencies (including dev for build)
RUN --mount=type=cache,id=pnpm,target=/pnpm/store \
    pnpm install --frozen-lockfile

# Stage 3: Build the application
FROM base AS builder

WORKDIR /app

# Copy dependencies from deps stage
COPY --from=deps /app/node_modules ./node_modules
COPY . .

# Build application
RUN pnpm run build

# Prune dev dependencies
RUN --mount=type=cache,id=pnpm,target=/pnpm/store \
    pnpm prune --prod

# Stage 4: Production runtime
FROM node:20-alpine AS runner

# Create non-root user for security
RUN addgroup --system --gid 1001 nodejs && \
    adduser --system --uid 1001 nextjs

WORKDIR /app

# Set environment variables
ENV NODE_ENV=staging
ENV PORT=3000
ENV HOSTNAME="0.0.0.0"

# Install production essentials only
RUN apk add --no-cache \
    curl \
    ca-certificates \
    tzdata \
    && rm -rf /var/cache/apk/*

# Copy built application
COPY --from=builder --chown=nextjs:nodejs /app/public ./public
COPY --from=builder --chown=nextjs:nodejs /app/.next/standalone ./
COPY --from=builder --chown=nextjs:nodejs /app/.next/static ./.next/static

# Copy static assets (images)
COPY --chown=nextjs:nodejs images-selected ./public/images

# Switch to non-root user
USER nextjs

# Expose port
EXPOSE 3000

# Health check
HEALTHCHECK --interval=30s --timeout=10s --start-period=40s --retries=3 \
    CMD curl -f http://localhost:3000/api/health || exit 1

# Start application
CMD ["node", "server.js"]
