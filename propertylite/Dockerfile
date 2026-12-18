FROM python:3.12-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app.py rets_property_sample.csv ./
EXPOSE 8080
# gunicorn instead of Flask's development server: two worker processes, production-grade request handling
CMD ["gunicorn", "--bind", "0.0.0.0:8080", "--workers", "2", "--access-logfile", "-", "app:app"]
