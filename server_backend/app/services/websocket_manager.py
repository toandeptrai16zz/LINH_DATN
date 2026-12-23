"""
WebSocket Connection Manager - tách riêng để tránh circular import.
Hỗ trợ broadcast toàn bộ hoặc lọc riêng theo user_email để bảo mật thiết bị riêng tư / chia sẻ.
"""
import json
from typing import Dict, Optional, Set
from fastapi import WebSocket


class ConnectionManager:
    def __init__(self):
        self.active_connections: Dict[WebSocket, Optional[str]] = {}

    async def connect(self, websocket: WebSocket, user_email: Optional[str] = None):
        await websocket.accept()
        norm_email = user_email.strip().lower() if user_email else None
        self.active_connections[websocket] = norm_email
        print(f"🔌 WebSocket connected ({norm_email or 'guest'})! Total: {len(self.active_connections)}")

    def disconnect(self, websocket: WebSocket):
        if websocket in self.active_connections:
            self.active_connections.pop(websocket, None)
        print(f"🔌 WebSocket disconnected. Total: {len(self.active_connections)}")

    async def broadcast(self, message: dict):
        """Gửi JSON tới tất cả Flutter clients đang kết nối (dùng cho sensor chung / thiết bị legacy)."""
        await self.broadcast_to_users(message, allowed_emails=None)

    async def broadcast_to_users(
        self,
        message: dict,
        allowed_emails: Optional[Set[str]] = None,
    ):
        """Gửi JSON chỉ tới các client có user_email nằm trong allowed_emails (None = tất cả)."""
        if not self.active_connections:
            return
        allowed_norm = {e.strip().lower() for e in allowed_emails if e} if allowed_emails is not None else None
        text = json.dumps(message, ensure_ascii=False, default=str)
        dead = []
        sent = 0
        for connection, conn_email in list(self.active_connections.items()):
            if allowed_norm is not None and conn_email not in allowed_norm:
                continue
            try:
                await connection.send_text(text)
                sent += 1
            except Exception:
                dead.append(connection)
        for d in dead:
            self.disconnect(d)
        if sent > 0:
            print(f"✅ Broadcast to {sent}/{len(self.active_connections)} WS clients: {message.get('event') or message.get('type','?')}")


# Singleton instance - import file này ở cả main.py lẫn mqtt_service.py
ws_manager = ConnectionManager()
