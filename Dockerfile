FROM dart:stable AS dart

FROM python:3.11-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
    clang \
    nodejs \
    rustc \
    && rm -rf /var/lib/apt/lists/*

COPY --from=dart /usr/lib/dart /usr/lib/dart
ENV DART_SDK=/usr/lib/dart
ENV PATH="${DART_SDK}/bin:${PATH}"

WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY server1.py .

ENV POLY_API_KEY=""

EXPOSE 5000
CMD ["gunicorn", "-b", "0.0.0.0:5000", "server1:app"]
