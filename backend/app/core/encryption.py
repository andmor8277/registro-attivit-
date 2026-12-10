import hashlib
import logging
import os

from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from sqlalchemy import text
from sqlalchemy.orm import Session

logger = logging.getLogger(__name__)

ENCRYPTION_KEY = os.environ.get("ENCRYPTION_KEY")
if not ENCRYPTION_KEY:
    raise RuntimeError("ENCRYPTION_KEY environment variable is required")

PGCRYPTO_AVAILABLE = os.environ.get("PGCRYPTO_AVAILABLE", "false").lower() == "true"

# Prefisso esadecimale fisso ("GCM1") per i nuovi ciphertext AES-256-GCM autenticati con
# nonce casuale da 96 bit. Tutto minuscolo hex (>= 66 char) per restare compatibile con i
# controlli di formato esistenti, distinguendosi univocamente dal legacy pgcrypto AES-CBC.
_GCM_PREFIX = b"GCM1"
_GCM_PREFIX_HEX = _GCM_PREFIX.hex()  # "47434d31"


def _derive_key(key: str) -> bytes:
    return hashlib.sha256(key.encode("utf-8")).digest()


def _is_hex_cipher(value: str) -> bool:
    return (
        isinstance(value, str)
        and len(value) >= 32
        and len(value) % 2 == 0
        and all(c in "0123456789abcdef" for c in value)
    )


def _encrypt_gcm(value: str, key: str) -> str:
    nonce = os.urandom(12)
    ct = AESGCM(_derive_key(key)).encrypt(nonce, value.encode("utf-8"), None)
    return (_GCM_PREFIX + nonce + ct).hex()


def _decrypt_gcm(value: str, key: str) -> str:
    raw = bytes.fromhex(value)
    nonce, ct = raw[4:16], raw[16:]
    return AESGCM(_derive_key(key)).decrypt(nonce, ct, None).decode("utf-8")


def set_encryption_key(new_key: str):
    global ENCRYPTION_KEY
    os.environ["ENCRYPTION_KEY"] = new_key
    ENCRYPTION_KEY = new_key


def safe_encrypt(db: Session, value: str) -> str:
    if not value or not PGCRYPTO_AVAILABLE:
        return value
    try:
        return _encrypt_gcm(value, ENCRYPTION_KEY)
    except Exception as e:
        logger.error(f"Encryption failed: {e}")
        raise


def safe_decrypt(db: Session, value: str) -> str:
    if not value or not PGCRYPTO_AVAILABLE:
        return value
    if not _is_hex_cipher(value):
        return value
    if value.startswith(_GCM_PREFIX_HEX) and len(value) >= 66:
        try:
            return _decrypt_gcm(value, ENCRYPTION_KEY)
        except Exception as e:
            logger.warning(f"Could not decrypt GCM: {e}")
            return value
    # Retrocompatibilita' con i ciphertext legacy prodotti da pgcrypto AES-CBC
    try:
        with db.begin_nested():
            decrypted = db.execute(
                text("SELECT convert_from(decrypt(decode(:val, 'hex'), :enc_key, 'aes'), 'UTF8')"),
                {"val": value, "enc_key": ENCRYPTION_KEY}
            ).scalar()
            return decrypted if decrypted else value
    except Exception as e:
        logger.warning(f"Could not decrypt: {e}")
        return value


def safe_decrypt_with_key(db: Session, value: str, key: str) -> str:
    if not value or not PGCRYPTO_AVAILABLE:
        return None
    if not _is_hex_cipher(value):
        return None
    if value.startswith(_GCM_PREFIX_HEX) and len(value) >= 66:
        try:
            return _decrypt_gcm(value, key)
        except Exception:
            return None
    try:
        with db.begin_nested():
            decrypted = db.execute(
                text("SELECT convert_from(decrypt(decode(:val, 'hex'), :enc_key, 'aes'), 'UTF8')"),
                {"val": value, "enc_key": key}
            ).scalar()
            return decrypted
    except Exception:
        return None


def safe_encrypt_with_key(db: Session, value: str, key: str) -> str:
    if not value or not PGCRYPTO_AVAILABLE:
        return value
    try:
        return _encrypt_gcm(value, key)
    except Exception as e:
        logger.error(f"Encryption failed: {e}")
        raise
