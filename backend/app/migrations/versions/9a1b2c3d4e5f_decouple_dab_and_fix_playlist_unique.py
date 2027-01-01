"""decouple dab and fix playlist unique constraint

Revision ID: 9a1b2c3d4e5f
Revises: 629183bd656d
Create Date: 2026-12-31 19:35:00.000000

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = '9a1b2c3d4e5f'
down_revision: Union[str, Sequence[str], None] = '629183bd656d'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Upgrade schema."""
    op.alter_column(
        'users',
        'ext_password_encrypted',
        existing_type=sa.String(),
        nullable=True,
    )
    op.create_unique_constraint(
        'uq_playlists_user_name',
        'playlists',
        ['user_id', 'name'],
    )


def downgrade() -> None:
    """Downgrade schema."""
    op.drop_constraint('uq_playlists_user_name', 'playlists', type_='unique')
    op.alter_column(
        'users',
        'ext_password_encrypted',
        existing_type=sa.String(),
        nullable=False,
    )
