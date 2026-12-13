#!/bin/sh
# Reads GEMINI_API_KEY from .env and starts the app in Chrome. Usage: ./run.sh   (or ./run.sh build)
cd "$(dirname "$0")"
[ -f .env ] || { echo "Create .env with GEMINI_API_KEY=your_key (see .env.example)"; exit 1; }
set -a; . ./.env; set +a
if [ "$1" = build ]; then exec flutter build web --release --dart-define=GEMINI_API_KEY="$GEMINI_API_KEY"; fi
exec flutter run -d chrome --dart-define=GEMINI_API_KEY="$GEMINI_API_KEY"
