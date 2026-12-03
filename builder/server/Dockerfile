# --------------------------------------------------------------------------
# Stage 1: AOT build
# --------------------------------------------------------------------------
FROM dart:3.13-sdk AS build

WORKDIR /app

# Resolve dependencies first so Docker can cache this layer.
# The build context is this directory only, so the workspace marker is removed
# for the container build; the repo's local workspace setup stays untouched.
COPY pubspec.yaml ./
RUN sed -i '/^resolution: workspace$/d' pubspec.yaml && dart pub get

COPY . .

# Keep the standalone resolution marker after the full source copy too.
RUN sed -i '/^resolution: workspace$/d' pubspec.yaml

# 1. Generate the AOT registry, proxies and runtime manifest under lib/_jetleaf/.
# 2. Compile the entrypoint to a native executable. The registrar is imported
#    by lib/builder.dart, so the binary survives tree-shaking.
RUN dart run jetleaf_tools:jl build
RUN mkdir -p build && dart compile exe lib/builder.dart -o build/builder.exe

# --------------------------------------------------------------------------
# Stage 2: Runtime (no SDK toolchain needed to run the compiled binary)
# --------------------------------------------------------------------------
FROM dart:3.13-sdk AS runtime

WORKDIR /app

# Keep resources and package metadata available to the compiled application.
COPY --from=build /app/ ./

ENV SERVER_HOST=0.0.0.0
ENV SERVER_PORT=8080

# Inject Firebase credentials at runtime (never bake them into the image):
#   FIREBASE_PROJECT_ID=<project id>
#   FIREBASE_SERVICE_ACCOUNT_JSON=<service account JSON>
# GOOGLE_APPLICATION_CREDENTIALS=/path/to/service-account.json is also supported
# as a fallback when a mounted secret file is preferred.

EXPOSE 8080

CMD ["./build/builder.exe"]
