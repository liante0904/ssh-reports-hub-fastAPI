import inspect
from types import SimpleNamespace
from unittest.mock import MagicMock

import pytest

from app import cache, dependencies
from app.exceptions import PermissionDeniedException


@pytest.mark.anyio
async def test_get_user_from_token_rejects_inactive_user(monkeypatch):
    monkeypatch.setattr(dependencies, "decode_access_token", lambda token, settings: {"sub": "42"})
    inactive_user = SimpleNamespace(id=42, status="inactive")

    fake_query = MagicMock()
    fake_query.filter.return_value.first.return_value = inactive_user
    fake_db = MagicMock()
    fake_db.query.return_value = fake_query

    with pytest.raises(PermissionDeniedException):
        result = dependencies.get_user_from_token(
            token="dummy-token",
            db=fake_db,
            settings=SimpleNamespace(),
        )
        if inspect.isawaitable(result):
            await result


@pytest.mark.anyio
async def test_cache_response_preserves_signature_and_falls_back_when_redis_unavailable(monkeypatch):
    async def _no_redis():
        return None

    monkeypatch.setattr(cache, "get_redis", _no_redis)

    @cache.cache_response(ttl=60, prefix="test_guard")
    async def sample_endpoint(request, item_id: int):
        return {"item_id": item_id}

    sig = inspect.signature(sample_endpoint)
    assert list(sig.parameters.keys()) == ["request", "item_id"]
    assert await sample_endpoint(request=SimpleNamespace(url="http://test/1"), item_id=7) == {"item_id": 7}


def test_app_main_does_not_contain_view_ddl_on_startup():
    from app import main as app_main

    source = inspect.getsource(app_main)
    assert "CREATE OR REPLACE VIEW" not in source
