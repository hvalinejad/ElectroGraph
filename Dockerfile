FROM node:22-alpine AS assets
WORKDIR /assets
RUN npm install --no-audit --no-fund vazir-font@30.1.0
FROM python:3.12-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app.py .
COPY data data
COPY static static
COPY --from=assets /assets/node_modules/vazir-font/dist/ /app/static/vendor/vazir/
ENV GRAPH_MODE=neo4j
EXPOSE 8000
CMD ["uvicorn","app:app","--host","0.0.0.0","--port","8000"]
