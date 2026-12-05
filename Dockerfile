# Stage 1: Build Flutter web app
# Version de Flutter figée (= "stable" de cirruslabs, qui ne publie pas au-delà de 3.44.0)
FROM ghcr.io/cirruslabs/flutter:3.44.0 AS build

WORKDIR /app

# Copy pubspec files
COPY pubspec.* ./

# Get dependencies
RUN flutter pub get

# Copy source code
COPY . .

# Build web app
RUN flutter build web --release

# Stage 2: Serve with nginx
FROM nginx:alpine

# Copy built web app to nginx
COPY --from=build /app/build/web /usr/share/nginx/html

# nginx:alpine écoute sur le port 80
EXPOSE 80
