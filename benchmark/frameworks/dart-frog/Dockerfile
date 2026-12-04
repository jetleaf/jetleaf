FROM dart:3.5-sdk AS build
WORKDIR /app
RUN dart pub global activate dart_frog_cli
COPY pubspec.* ./
RUN dart pub get
COPY . .
RUN dart pub global run dart_frog_cli:dart_frog build
RUN mkdir -p build/public
RUN dart compile exe build/bin/server.dart -o build/bin/server

FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates && rm -rf /var/lib/apt/lists/*
COPY --from=build /app/build/bin/server /app/bin/server
COPY --from=build /app/build/public /app/public
EXPOSE 8080
CMD ["/app/bin/server"]
