# --------------------------------------------------------------------------
# Stage 1: AOT build
# --------------------------------------------------------------------------
FROM dart:3.13-sdk AS build

WORKDIR /app

# Resolve dependencies first so Docker can cache this layer.
COPY pubspec.yaml ./
RUN dart pub get

COPY . .

# 1. Generate the AOT registry, proxies and runtime manifest under lib/_jetleaf/.
# 2. Compile the entrypoint to a native executable. The registrar is imported
#    by lib/builder.dart, so the binary survives tree-shaking.
RUN dart run jetleaf_tools:jl build
RUN dart compile exe lib/builder.dart -o build/builder.exe

# --------------------------------------------------------------------------
# Stage 2: Runtime (no SDK toolchain needed to run the compiled binary)
# --------------------------------------------------------------------------
FROM dart:3.13-sdk AS runtime

WORKDIR /app

# Keep resources and package metadata available to the compiled application.
COPY --from=build /app/ ./

ENV SERVER_HOST=0.0.0.0
ENV SERVER_PORT=8080

EXPOSE 8080

CMD ["./build/builder.exe"]
