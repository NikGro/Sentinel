# Argus Predict: Rechenkern der Lagevoraussicht (Python, LightGBM). Nur intern für den Sentinel-Server erreichbar.
FROM python:3.13-slim
RUN apt-get update && apt-get install -y --no-install-recommends libgomp1 libexpat1 && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY hwe ./hwe
COPY seed ./seed
ENV HWE_DATA=/data PYTHONUNBUFFERED=1 TZ=Europe/Berlin ARGUS_PORT=8501
VOLUME /data
EXPOSE 8501
HEALTHCHECK --interval=60s --timeout=10s CMD python -c "import urllib.request;urllib.request.urlopen('http://localhost:8501/gesundheit')"
CMD ["python", "-m", "hwe.api"]
