FROM python:3.12-slim
RUN apt-get update && apt-get install -y --no-install-recommends libglib2.0-0 && rm -rf /var/lib/apt/lists/*
RUN pip install --no-cache-dir opencv-python-headless pypdfium2 pillow numpy && (pip install --no-cache-dir zxing-cpp || true)
WORKDIR /app
COPY app.py .
USER nobody
EXPOSE 8000
CMD ["python", "app.py"]
