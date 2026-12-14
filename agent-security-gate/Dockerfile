# Non-root container image for deploying the Layer-4 triage agent into snet-app (10.10.3.0/24).
FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    GUARDRAILS_ENABLED=true \
    BACKEND=llm \
    LLM_AUTH=entra

WORKDIR /app

COPY pyproject.toml ./
COPY demo_agent ./demo_agent
COPY redteam ./redteam
COPY scripts ./scripts

RUN pip install --no-cache-dir --upgrade pip \
    && pip install --no-cache-dir ".[mcp,azure]" \
    && useradd --create-home --uid 10001 appuser

USER 10001
EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/health', timeout=3)"

CMD ["uvicorn", "demo_agent.app:app", "--host", "0.0.0.0", "--port", "8000"]
