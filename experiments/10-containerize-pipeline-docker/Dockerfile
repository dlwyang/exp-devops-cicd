# Build stage: turn the lock file into wheels
FROM python:3.12-slim AS build
WORKDIR /app
COPY requirements.lock .
RUN pip wheel --no-cache-dir -r requirements.lock -w /wheels

# Runtime stage: only the wheels and the code, no build tools
FROM python:3.12-slim
COPY --from=build /wheels /wheels
RUN pip install --no-cache-dir /wheels/* && rm -rf /wheels
WORKDIR /app
COPY src/ /app/src
USER 1000
ENTRYPOINT ["python", "-m", "src.pipeline"]
