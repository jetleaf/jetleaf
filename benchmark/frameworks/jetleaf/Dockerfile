FROM dart:3.13.4-sdk AS build

WORKDIR /app

COPY pubspec.* ./
RUN dart pub get

COPY . .
RUN dart run jetleaf_tools build \
 && dart compile exe bin/main.dart -o /app/server

FROM debian:bookworm-slim

RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates \
 && rm -rf /var/lib/apt/lists/*

# Jetleaf's AOT binary still needs the project source tree at runtime: its
# runtime type materializer resolves pod classes from the generated registry
# and package sources. Only the Dart SDK is removed from the final image.
COPY --from=build /app/server /usr/local/bin/server
COPY --from=build /app /app/project
WORKDIR /app/project

EXPOSE 8080
CMD ["/usr/local/bin/server"]
