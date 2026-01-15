from typing import Optional
from datetime import datetime
from pydantic import BaseModel, Field


class RiskSignal(BaseModel):
    ip: str
    risk_score: int
    timestamp: Optional[str] = Field(
        default_factory=lambda: datetime.utcnow().isoformat()
    )
