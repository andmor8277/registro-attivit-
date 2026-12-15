from sqlalchemy import text
from ..database import engine, Base

ALLOWED_TABLES = frozenset({'utenti', 'categorie', 'persone', 'registro', 'convocazioni'})

def run_migrations():
    with engine.connect() as conn:
        has_lock = False
        try:
            conn.execute(text("SELECT pg_advisory_lock(84729103)"))
            conn.commit()
            has_lock = True
        except Exception as e:
            print(f"Migration: Could not acquire advisory lock: {e}")
        try:
            # create_all QUI, non in main.py all'import. Stava la' e ogni worker uvicorn lo
            # eseguiva per conto proprio: i 4 figli di `--workers 4` correvano contemporaneamente
            # sulla CREATE SEQUENCE della stessa tabella e tre morivano con
            # psycopg2.errors.UniqueViolation su pg_class_relname_nsp_index (su PROD, al deploy dei
            # tornei del 2026-11-20: SpawnProcess-1/2/3 morti, uvicorn li ha respawnti e i nuovi
            # sono partiti puliti perche' la tabella ormai c'era -- nessun downtime, ma il difetto
            # si ripresenta a ogni tabella nuova).
            #
            # Due dettagli non ovvi:
            #  - si passa `conn`, non `engine`: le advisory lock sono di SESSIONE, quindi un
            #    create_all che prendesse una connessione diversa dal pool sarebbe di nuovo fuori
            #    dalla lock che dovrebbe proteggerlo;
            #  - si salta se la lock non c'e': in quel caso un altro processo la sta gia' facendo,
            #    e riprovarci in parallelo e' esattamente la corsa di prima.
            if has_lock:
                # create_all non crea nulla se i modelli non sono ancora stati importati:
                # Base.metadata si popola quando i moduli dei modelli vengono importati. main.py
                # chiama run_migrations() DOPO `from .routers import ...`, che e' quello che li
                # registra (verificato: 32 tabelle registrate). Se qualcuno spostasse la chiamata
                # prima degli import, qui dentro sarebbe un no-op silenzioso e le tabelle nuove non
                # nascerebbero mai: meglio che lo dica, perche' l'errore si vedrebbe solo molto
                # dopo, come una tabella che "doveva essere creata all'avvio".
                if not Base.metadata.tables:
                    print("Migration: ATTENZIONE Base.metadata e' vuoto, create_all non creera' nulla")
                else:
                    try:
                        Base.metadata.create_all(bind=conn)
                        conn.commit()
                    except Exception as e:
                        print(f"Migration warning (create_all): {e}")
                        conn.rollback()
            else:
                print("Migration: create_all saltato, nessun processo detiene la lock")

            result = conn.execute(text(
                "SELECT table_name FROM information_schema.tables WHERE table_name = :tn"
            ), {"tn": "societa"})
            if result.fetchone() is None:
                conn.execute(text("""
                    CREATE TABLE societa (
                        id SERIAL PRIMARY KEY,
                        nome VARCHAR(100) NOT NULL,
                        nome_breve VARCHAR(50),
                        logo VARCHAR(200),
                        logosponsor VARCHAR(200),
                        colore_primario VARCHAR(7) DEFAULT '#dc2626',
                        colore_secondario VARCHAR(7) DEFAULT '#1f2937',
                        is_attiva INTEGER DEFAULT 1
                    )
                """))
                conn.commit()
                print("Migration: Created societa table")

            for table in ALLOWED_TABLES:
                try:
                    result = conn.execute(text(
                        "SELECT column_name FROM information_schema.columns "
                        "WHERE table_name = :tn AND column_name = 'societa_id'"
                    ), {"tn": table})
                    if result.fetchone() is None:
                        conn.execute(text(
                            "ALTER TABLE " + table +
                            " ADD COLUMN societa_id INTEGER REFERENCES societa(id)"
                        ))
                        conn.commit()
                        print(f"Migration: Added societa_id to {table}")
                except Exception:
                    pass

            try:
                result = conn.execute(text(
                    "SELECT column_name FROM information_schema.columns "
                    "WHERE table_name = 'utenti' AND column_name = 'is_super_admin'"
                ))
                if result.fetchone() is None:
                    conn.execute(text(
                        "ALTER TABLE utenti ADD COLUMN is_super_admin INTEGER DEFAULT 0"
                    ))
                    conn.commit()
                    print("Migration: Added is_super_admin to utenti")
            except Exception:
                pass

            try:
                result = conn.execute(text(
                    "SELECT id FROM utenti WHERE username = :un LIMIT 1"
                ), {"un": "admin"})
                admin_user = result.fetchone()
                if admin_user:
                    conn.execute(text(
                        "UPDATE utenti SET is_super_admin = 1, is_admin = 1 "
                        "WHERE username = :un"
                    ), {"un": "admin"})
                    conn.commit()
                    print("Migration: Set admin user as super_admin")
            except Exception:
                pass

            try:
                conn.execute(text(
                    "UPDATE utenti SET is_super_admin = 0 "
                    "WHERE username != :un AND is_super_admin IS NULL"
                ), {"un": "admin"})
                conn.commit()
            except Exception:
                pass

            try:
                result = conn.execute(text("SELECT COUNT(*) FROM societa"))
                count = result.fetchone()
                if count and count[0] == 0:
                    conn.execute(text("""
                        INSERT INTO societa (nome, nome_breve, colore_primario, colore_secondario)
                        VALUES ('RedTigers 1957', 'RedTigers', '#dc2626', '#1f2937')
                    """))
                    conn.commit()
                    print("Migration: Created default society")
            except Exception:
                pass

            try:
                result = conn.execute(text(
                    "SELECT column_name FROM information_schema.columns "
                    "WHERE table_name = 'catalogo_esercizi' AND column_name = 'spazio'"
                ))
                if result.fetchone() is None:
                    conn.execute(text(
                        "ALTER TABLE catalogo_esercizi ADD COLUMN spazio VARCHAR(50)"
                    ))
                    conn.execute(text(
                        "ALTER TABLE catalogo_esercizi ADD COLUMN tempo VARCHAR(50)"
                    ))
                    conn.commit()
                    print("Migration: Added spazio and tempo columns to catalogo_esercizi")
            except Exception as e:
                print(f"Migration warning (non-critical): {e}")
                conn.rollback()

            # visibilita and societa_id on catalogo_esercizi
            try:
                result = conn.execute(text(
                    "SELECT column_name FROM information_schema.columns "
                    "WHERE table_name = 'catalogo_esercizi' AND column_name = 'visibilita'"
                ))
                if result.fetchone() is None:
                    conn.execute(text(
                        "ALTER TABLE catalogo_esercizi ADD COLUMN visibilita VARCHAR(20) NOT NULL DEFAULT 'pubblico'"
                    ))
                    conn.commit()
                    print("Migration: Added visibilita to catalogo_esercizi")
            except Exception as e:
                print(f"Migration warning (visibilita): {e}")
                conn.rollback()

            try:
                result = conn.execute(text(
                    "SELECT column_name FROM information_schema.columns "
                    "WHERE table_name = 'catalogo_esercizi' AND column_name = 'societa_id'"
                ))
                if result.fetchone() is None:
                    conn.execute(text(
                        "ALTER TABLE catalogo_esercizi ADD COLUMN societa_id INTEGER REFERENCES societa(id)"
                    ))
                    conn.commit()
                    print("Migration: Added societa_id to catalogo_esercizi")
            except Exception as e:
                print(f"Migration warning (catalogo societa_id): {e}")
                conn.rollback()

            try:
                result = conn.execute(text(
                    "SELECT column_name FROM information_schema.columns "
                    "WHERE table_name = 'allenamenti_elemento' AND column_name = 'size'"
                ))
                if result.fetchone() is None:
                    conn.execute(text(
                        "ALTER TABLE allenamenti_elemento ADD COLUMN size FLOAT"
                    ))
                    conn.commit()
                    print("Migration: Added size to allenamenti_elemento")
            except Exception as e:
                print(f"Migration warning (elemento size): {e}")
                conn.rollback()

            try:
                result = conn.execute(text(
                    "SELECT table_name FROM information_schema.tables WHERE table_name = :tn"
                ), {"tn": "partite"})
                if result.fetchone() is None:
                    conn.execute(text("""
                        CREATE TABLE partite (
                            id SERIAL PRIMARY KEY,
                            categoria_id INTEGER NOT NULL REFERENCES categorie(id),
                            data_partite DATE NOT NULL,
                             ora TIME,
                             ora_presentazione TIME,
                             avversario VARCHAR(100),
                            campo VARCHAR(100),
                            indirizzo VARCHAR(200),
                            casa_fuori VARCHAR(10),
                            mister_id INTEGER,
                            risultato VARCHAR(20),
                            goal_punti INTEGER DEFAULT 0,
                            goal_contro INTEGER DEFAULT 0,
                            note TEXT,
                            societa_id INTEGER REFERENCES societa(id)
                        )
                    """))
                    conn.commit()
                    print("Migration: Created partite table")
            except Exception as e:
                print(f"Migration warning (partite table): {e}")
                conn.rollback()

            for col_name, col_type in [('indirizzo', 'VARCHAR(200)'), ('casa_fuori', 'VARCHAR(10)'), ('mister_id', 'INTEGER'), ('ora_presentazione', 'TIME'), ('livello', 'VARCHAR(50)')]:
                try:
                    result = conn.execute(text(
                        "SELECT column_name FROM information_schema.columns "
                        "WHERE table_name = 'partite' AND column_name = :cn"
                    ), {"cn": col_name})
                    if result.fetchone() is None:
                        conn.execute(text(
                            f"ALTER TABLE partite ADD COLUMN {col_name} {col_type}"
                        ))
                        conn.commit()
                        print(f"Migration: Added {col_name} to partite")
                except Exception:
                    pass

            # Weekend table
            try:
                conn.execute(text("""
                    CREATE TABLE IF NOT EXISTS weekend (
                        id SERIAL PRIMARY KEY,
                        nome VARCHAR(100) NOT NULL,
                        data_inizio DATE NOT NULL,
                        data_fine DATE NOT NULL,
                        societa_id INTEGER REFERENCES societa(id)
                    )
                """))
                conn.commit()
                print("Migration: Created weekend table")
            except Exception as e:
                print(f"Migration warning (weekend table): {e}")
                conn.rollback()

            # weekend_id on partite
            try:
                result = conn.execute(text(
                    "SELECT column_name FROM information_schema.columns "
                    "WHERE table_name = 'partite' AND column_name = 'weekend_id'"
                ))
                if result.fetchone() is None:
                    conn.execute(text(
                        "ALTER TABLE partite ADD COLUMN weekend_id INTEGER"
                    ))
                    conn.commit()
                    print("Migration: Added weekend_id to partite")
            except Exception:
                pass

            # Spogliatoi table
            try:
                conn.execute(text("""
                    CREATE TABLE IF NOT EXISTS spogliatoi (
                        id SERIAL PRIMARY KEY,
                        etichetta VARCHAR(100) NOT NULL,
                        ordine INTEGER DEFAULT 0,
                        societa_id INTEGER REFERENCES societa(id)
                    )
                """))
                conn.commit()
                print("Migration: Created spogliatoi table")
            except Exception as e:
                print(f"Migration warning (spogliatoi table): {e}")
                conn.rollback()

            # Spogliatoi assegnazioni table
            try:
                conn.execute(text("""
                    CREATE TABLE IF NOT EXISTS spogliatoi_assegnazioni (
                        id SERIAL PRIMARY KEY,
                        spogliatoio_id INTEGER REFERENCES spogliatoi(id),
                        categoria_id INTEGER REFERENCES categorie(id),
                        nome_squadra_esterna VARCHAR(100),
                        tipo VARCHAR(20) DEFAULT 'casa',
                        data_inizio DATE,
                        weekend_id INTEGER,
                        societa_id INTEGER REFERENCES societa(id)
                    )
                """))
                conn.commit()
                print("Migration: Created spogliatoi_assegnazioni table")
            except Exception as e:
                print(f"Migration warning (spogliatoi_assegnazioni table): {e}")
                conn.rollback()

            # Add ora_allenamento column to categorie table
            try:
                conn.execute(text("ALTER TABLE categorie ADD COLUMN ora_allenamento VARCHAR(10)"))
                conn.commit()
                print("Migration: Added ora_allenamento column to categorie table")
            except Exception as e:
                print(f"Migration warning (ora_allenamento column): {e}")
                conn.rollback()

            # Add data column to spogliatoi_assegnazioni table (per-day assignments)
            try:
                conn.execute(text("ALTER TABLE spogliatoi_assegnazioni ADD COLUMN data DATE"))
                conn.commit()
                print("Migration: Added data column to spogliatoi_assegnazioni table")
            except Exception as e:
                print(f"Migration warning (assegnazioni data column): {e}")
                conn.rollback()

            # Campi da gioco table
            try:
                conn.execute(text("""
                    CREATE TABLE IF NOT EXISTS campi_da_gioco (
                        id SERIAL PRIMARY KEY,
                        etichetta VARCHAR(100) NOT NULL,
                        ordine INTEGER DEFAULT 0,
                        societa_id INTEGER REFERENCES societa(id)
                    )
                """))
                conn.commit()
                print("Migration: Created campi_da_gioco table")
            except Exception as e:
                print(f"Migration warning (campi_da_gioco table): {e}")
                conn.rollback()

            try:
                conn.execute(text("ALTER TABLE campi_da_gioco ADD COLUMN tipo_campo VARCHAR(5) DEFAULT '11'"))
                conn.commit()
                print("Migration: Added tipo_campo to campi_da_gioco")
            except Exception as e:
                print(f"Migration warning (campi_da_gioco tipo_campo): {e}")
                conn.rollback()

            # Campi assegnazioni table
            try:
                conn.execute(text("""
                    CREATE TABLE IF NOT EXISTS campi_assegnazioni (
                        id SERIAL PRIMARY KEY,
                        campo_id INTEGER REFERENCES campi_da_gioco(id),
                        categoria_id INTEGER REFERENCES categorie(id),
                        nome_squadra_esterna VARCHAR(100),
                        tipo VARCHAR(20) DEFAULT 'casa',
                        data_inizio DATE,
                        data DATE,
                        weekend_id INTEGER,
                        societa_id INTEGER REFERENCES societa(id)
                    )
                """))
                conn.commit()
                print("Migration: Created campi_assegnazioni table")
            except Exception as e:
                print(f"Migration warning (campi_assegnazioni table): {e}")
                conn.rollback()

            try:
                conn.execute(text("ALTER TABLE campi_assegnazioni ADD COLUMN metacampo VARCHAR(2)"))
                conn.commit()
                print("Migration: Added metacampo to campi_assegnazioni")
            except Exception as e:
                print(f"Migration warning (campi_assegnazioni metacampo): {e}")
                conn.rollback()

            # is_default column for default week template
            try:
                conn.execute(text("ALTER TABLE spogliatoi_assegnazioni ADD COLUMN is_default BOOLEAN DEFAULT FALSE"))
                conn.commit()
                print("Migration: Added is_default to spogliatoi_assegnazioni")
            except Exception as e:
                print(f"Migration warning (spogliatoi_assegnazioni is_default): {e}")
                conn.rollback()

            try:
                conn.execute(text("ALTER TABLE campi_assegnazioni ADD COLUMN is_default BOOLEAN DEFAULT FALSE"))
                conn.commit()
                print("Migration: Added is_default to campi_assegnazioni")
            except Exception as e:
                print(f"Migration warning (campi_assegnazioni is_default): {e}")
                conn.rollback()

            # Presenze allenatori table
            try:
                conn.execute(text("""
                    CREATE TABLE IF NOT EXISTS presenze_allenatori (
                        id SERIAL PRIMARY KEY,
                        utente_id INTEGER REFERENCES utenti(id),
                        data DATE NOT NULL,
                        codice VARCHAR(5) REFERENCES codici.codice,
                        societa_id INTEGER REFERENCES societa(id)
                    )
                """))
                conn.commit()
                print("Migration: Created presenze_allenatori table (utente_id)")
            except Exception as e:
                print(f"Migration warning (presenze_allenatori table): {e}")
                conn.rollback()

            # Rename allenatore_id -> utente_id if needed
            try:
                result = conn.execute(text(
                    "SELECT column_name FROM information_schema.columns "
                    "WHERE table_name = 'presenze_allenatori' AND column_name = 'allenatore_id'"
                ))
                if result.fetchone():
                    conn.execute(text("ALTER TABLE presenze_allenatori RENAME COLUMN allenatore_id TO utente_id"))
                    conn.commit()
                    print("Migration: Renamed allenatore_id -> utente_id in presenze_allenatori")
            except Exception:
                pass

            # Add societa_id to gruppi and populate from categorie
            try:
                result = conn.execute(text(
                    "SELECT column_name FROM information_schema.columns "
                    "WHERE table_name = 'gruppi' AND column_name = 'societa_id'"
                ))
                if result.fetchone() is None:
                    conn.execute(text(
                        "ALTER TABLE gruppi ADD COLUMN societa_id INTEGER REFERENCES societa(id)"
                    ))
                    conn.commit()
                    print("Migration: Added societa_id to gruppi")
            except Exception:
                pass

            try:
                conn.execute(text("""
                    UPDATE gruppi g SET societa_id = c.societa_id
                    FROM categorie c
                    WHERE g.categoria_id = c.id AND g.societa_id IS NULL
                """))
                conn.commit()
                print("Migration: Populated gruppi.societa_id from categorie")
            except Exception:
                pass

            # Assign gruppo "Pigna" to categoria "Test2013"
            try:
                conn.execute(text("""
                    UPDATE gruppi SET categoria_id = (SELECT id FROM categorie WHERE nome = :cn LIMIT 1)
                    WHERE nome = :gn AND categoria_id IS NULL
                """), {"cn": "TEST2", "gn": "Pigna"})
                conn.commit()
                print("Migration: Assigned gruppo Pigna to categoria Test2013")
            except Exception:
                pass

            # Remove unique constraint on gruppi.nome (needed for multiple "Portieri" groups)
            try:
                conn.execute(text("ALTER TABLE gruppi DROP CONSTRAINT IF EXISTS gruppi_nome_key"))
                conn.commit()
                print("Migration: Dropped gruppi.nome unique constraint")
            except Exception as e:
                print(f"Migration warning (drop gruppi_nome_key): {e}")

            # Create "Portieri" group for every active category that doesn't have one
            try:
                cats = conn.execute(text("""
                    SELECT c.id, c.societa_id FROM categorie c
                    WHERE c.is_portieri = 0 AND c.is_archiviata = 0
                    AND NOT EXISTS (
                        SELECT 1 FROM gruppi g
                        WHERE g.categoria_id = c.id AND LOWER(g.nome) = 'portieri'
                    )
                """)).fetchall()
                created = 0
                for cat in cats:
                    try:
                        conn.execute(text("""
                            INSERT INTO gruppi (nome, categoria_id, societa_id)
                            VALUES ('Portieri', :cid, :sid)
                        """), {"cid": cat.id, "sid": cat.societa_id})
                        created += 1
                    except Exception:
                        pass
                conn.commit()
                print(f"Migration: Created Portieri groups for {created} categories")
            except Exception as e:
                print(f"Migration error (Portieri groups): {e}")

            try:
                conn.execute(text("""
                    CREATE TABLE IF NOT EXISTS valutazioni (
                        id SERIAL PRIMARY KEY,
                        persona_id INTEGER REFERENCES persone(id),
                        categoria_id INTEGER REFERENCES categorie(id),
                        tecnica INTEGER,
                        velocita INTEGER,
                        resistenza INTEGER,
                        attitudine INTEGER,
                        posizione INTEGER,
                        gioco_di_testa INTEGER,
                        tiro INTEGER,
                        passaggio INTEGER,
                        dribbling INTEGER,
                        disciplina INTEGER,
                        note TEXT
                    )
                """))
                conn.commit()
                print("Migration: Created valutazioni table")
            except Exception as e:
                print(f"Migration warning (valutazioni table): {e}")
                conn.rollback()

            # Infortuni table
            try:
                conn.execute(text("""
                    CREATE TABLE IF NOT EXISTS infortuni (
                        id SERIAL PRIMARY KEY,
                        persona_id INTEGER NOT NULL REFERENCES persone(id),
                        categoria_id INTEGER REFERENCES categorie(id),
                        societa_id INTEGER NOT NULL REFERENCES societa(id),
                        data_inizio DATE NOT NULL,
                        giorni_assenza INTEGER NOT NULL DEFAULT 0,
                        data_fine DATE,
                        tipo_infortunio VARCHAR(100),
                        note TEXT,
                        creato_il TIMESTAMP
                    )
                """))
                conn.commit()
                print("Migration: Created infortuni table")
            except Exception as e:
                print(f"Migration warning (infortuni table): {e}")
                conn.rollback()

            try:
                conn.execute(text("""
                    CREATE TABLE IF NOT EXISTS openday (
                        id SERIAL PRIMARY KEY,
                        societa_id INTEGER REFERENCES societa(id),
                        nome VARCHAR(100) NOT NULL,
                        cognome VARCHAR(100) NOT NULL,
                        data_nascita DATE NOT NULL,
                        iscritto BOOLEAN DEFAULT FALSE,
                        persona_id INTEGER REFERENCES persone(id),
                        creato_il TIMESTAMP
                    )
                """))
                conn.commit()
                print("Migration: Created openday table")
            except Exception as e:
                print(f"Migration warning (openday table): {e}")
                conn.rollback()

            openday_columns = [
                ("date_prova", "ALTER TABLE openday ADD COLUMN date_prova JSONB DEFAULT '[]'"),
                ("nulla_osta", "ALTER TABLE openday ADD COLUMN nulla_osta BOOLEAN DEFAULT FALSE"),
                ("certificato_medico", "ALTER TABLE openday ADD COLUMN certificato_medico BOOLEAN DEFAULT FALSE"),
                ("scadenza_certificato", "ALTER TABLE openday ADD COLUMN scadenza_certificato DATE"),
                ("tel_papa", "ALTER TABLE openday ADD COLUMN tel_papa VARCHAR(20)"),
                ("tel_mamma", "ALTER TABLE openday ADD COLUMN tel_mamma VARCHAR(20)"),
                ("email_papa", "ALTER TABLE openday ADD COLUMN email_papa VARCHAR(100)"),
                ("email_mamma", "ALTER TABLE openday ADD COLUMN email_mamma VARCHAR(100)"),
            ]
            for col_name, col_sql in openday_columns:
                try:
                    result = conn.execute(text(
                        "SELECT column_name FROM information_schema.columns "
                        "WHERE table_name = 'openday' AND column_name = :col"
                    ), {"col": col_name})
                    if result.fetchone() is None:
                        conn.execute(text(col_sql))
                        conn.commit()
                except Exception as e:
                    print(f"Migration warning (openday {col_name}): {e}")
                    conn.rollback()

            try:
                result = conn.execute(text(
                    "SELECT table_name FROM information_schema.tables WHERE table_name = 'planning_eventi'"
                ))
                if result.fetchone() is None:
                    conn.execute(text("""
                        CREATE TABLE planning_eventi (
                            id SERIAL PRIMARY KEY,
                            categoria_id INTEGER REFERENCES categorie(id) NOT NULL,
                            societa_id INTEGER REFERENCES societa(id) NOT NULL,
                            data DATE NOT NULL,
                            tipo VARCHAR(20) NOT NULL,
                            titolo VARCHAR(200),
                            note TEXT,
                            creato_il TIMESTAMP
                        )
                    """))
                    conn.commit()
                    print("Migration: Created planning_eventi table")
            except Exception as e:
                print(f"Migration warning (planning_eventi): {e}")
                conn.rollback()

            # parent_id on categorie for category hierarchy
            try:
                result = conn.execute(text(
                    "SELECT column_name FROM information_schema.columns "
                    "WHERE table_name = 'categorie' AND column_name = 'parent_id'"
                ))
                if result.fetchone() is None:
                    conn.execute(text(
                        "ALTER TABLE categorie ADD COLUMN parent_id INTEGER REFERENCES categorie(id)"
                    ))
                    conn.commit()
                    print("Migration: Added parent_id to categorie")
            except Exception as e:
                print(f"Migration warning (categorie parent_id): {e}")
                conn.rollback()

            # orari_giorni on categorie for per-day training times
            try:
                result = conn.execute(text(
                    "SELECT column_name FROM information_schema.columns "
                    "WHERE table_name = 'categorie' AND column_name = 'orari_giorni'"
                ))
                if result.fetchone() is None:
                    conn.execute(text(
                        "ALTER TABLE categorie ADD COLUMN orari_giorni JSONB"
                    ))
                    conn.commit()
                    print("Migration: Added orari_giorni to categorie")
            except Exception as e:
                print(f"Migration warning (categorie orari_giorni): {e}")
                conn.rollback()

            # Create Agonistica and Scuola Calcio parent categories and Under categories
            try:
                result = conn.execute(text(
                    "SELECT id FROM categorie WHERE nome = :n AND parent_id IS NULL"
                ), {"n": "Agonistica"})
                if result.fetchone() is None:
                    # Get societa_id from existing categories
                    societa_result = conn.execute(text(
                        "SELECT DISTINCT societa_id FROM categorie LIMIT 1"
                    ))
                    societa_row = societa_result.fetchone()
                    societa_id = societa_row[0] if societa_row else 1

                    # Create Agonistica parent
                    conn.execute(text("""
                        INSERT INTO categorie (societa_id, nome, parent_id, is_portieri, is_archiviata)
                        VALUES (:sid, 'Agonistica', NULL, 0, 0)
                    """), {"sid": societa_id})

                    # Create Scuola Calcio parent
                    conn.execute(text("""
                        INSERT INTO categorie (societa_id, nome, parent_id, is_portieri, is_archiviata)
                        VALUES (:sid, 'Scuola Calcio', NULL, 0, 0)
                    """), {"sid": societa_id})
                    conn.commit()

                    # Get the parent IDs
                    ag_result = conn.execute(text(
                        "SELECT id FROM categorie WHERE nome = 'Agonistica' AND parent_id IS NULL"
                    ))
                    agonistica_id = ag_result.fetchone()[0]

                    sc_result = conn.execute(text(
                        "SELECT id FROM categorie WHERE nome = 'Scuola Calcio' AND parent_id IS NULL"
                    ))
                    scuola_id = sc_result.fetchone()[0]

                    # Create Under categories under Agonistica
                    under_cats = [
                        ('Under 14', 2012, '1,3,5', '16:00'),
                        ('Under 15', 2011, '1,3,5', '16:30'),
                        ('Under 16', 2010, '1,3,5', '17:00'),
                        ('Under 17', 2009, '1,3,5', '17:30'),
                        ('Under 18', 2008, '1,3,5', '18:00'),
                        ('Under 19', 2007, '1,3,5', '18:30'),
                    ]
                    for nome, anno, giorni, ora in under_cats:
                        conn.execute(text("""
                            INSERT INTO categorie (societa_id, nome, anno, giorni, ora_allenamento, parent_id, is_portieri, is_archiviata, stagione)
                            VALUES (:sid, :nome, :anno, :giorni, :ora, :pid, 0, 0, 2025)
                        """), {"sid": societa_id, "nome": nome, "anno": anno, "giorni": giorni, "ora": ora, "pid": agonistica_id})
                    conn.commit()

                    # Set existing non-portieri categories under Scuola Calcio
                    conn.execute(text("""
                        UPDATE categorie SET parent_id = :pid
                        WHERE parent_id IS NULL AND is_portieri = 0 AND nome NOT IN ('Agonistica', 'Scuola Calcio')
                    """), {"pid": scuola_id})
                    conn.commit()

                    # Delete TEST categories and their test players
                    conn.execute(text("""
                        DELETE FROM persone WHERE categoria_id IN (
                            SELECT id FROM categorie WHERE nome LIKE 'TEST%'
                        )
                    """))
                    conn.execute(text("""
                        DELETE FROM categorie WHERE nome LIKE 'TEST%'
                    """))
                    conn.commit()

                    print("Migration: Created Agonistica, Scuola Calcio, Under categories, and cleaned TEST")
            except Exception as e:
                print(f"Migration warning (category hierarchy): {e}")
                conn.rollback()

            # schede_allenamento table for GPS training data
            try:
                result = conn.execute(text(
                    "SELECT table_name FROM information_schema.tables WHERE table_name = :tn"
                ), {"tn": "schede_allenamento"})
                if result.fetchone() is None:
                    conn.execute(text("""
                        CREATE TABLE schede_allenamento (
                            id SERIAL PRIMARY KEY,
                            persona_id INTEGER REFERENCES persone(id) NOT NULL,
                            categoria_id INTEGER REFERENCES categorie(id) NOT NULL,
                            societa_id INTEGER REFERENCES societa(id) NOT NULL,
                            data DATE NOT NULL,
                            distanza_totale FLOAT,
                            distanza_alta_velocita FLOAT,
                            distanza_sprint FLOAT,
                            velocita_massima FLOAT,
                            accelerazioni INTEGER,
                            decelerazioni INTEGER,
                            metabolic_power FLOAT,
                            player_load FLOAT,
                            calorie FLOAT,
                            tempo_lavoro INTEGER,
                            rpe INTEGER,
                            note TEXT,
                            creato_il TIMESTAMP
                        )
                    """))
                    conn.commit()
                    print("Migration: Created schede_allenamento table")
            except Exception as e:
                print(f"Migration warning (schede_allenamento): {e}")
                conn.rollback()

            try:
                conn.execute(text("UPDATE codici SET codice='I' WHERE codice='Ai'"))
                conn.execute(text("UPDATE registro SET codice='I' WHERE codice='Ai'"))
                conn.commit()
                print("Migration: Renamed codice Ai -> I (Infortunato)")
            except Exception as e:
                print(f"Migration warning (Ai->I): {e}")
                conn.rollback()

            try:
                result = conn.execute(text(
                    "SELECT column_name FROM information_schema.columns "
                    "WHERE table_name = 'convocazione_giocatori' AND column_name = 'non_presente'"
                ))
                if result.fetchone() is None:
                    conn.execute(text(
                        "ALTER TABLE convocazione_giocatori ADD COLUMN non_presente INTEGER DEFAULT 0"
                    ))
                    conn.commit()
                    print("Migration: Added non_presente to convocazione_giocatori")
            except Exception as e:
                print(f"Migration warning (non_presente): {e}")
                conn.rollback()

            # Resize tel_papa/tel_mamma for encrypted values
            try:
                conn.execute(text("ALTER TABLE persone ALTER COLUMN tel_papa TYPE VARCHAR(255)"))
                conn.execute(text("ALTER TABLE persone ALTER COLUMN tel_mamma TYPE VARCHAR(255)"))
                conn.commit()
                print("Migration: Resized tel_papa/tel_mamma to VARCHAR(255)")
            except Exception as e:
                print(f"Migration warning (resize tel): {e}")
                conn.rollback()

            # Add sesso to persone
            try:
                result = conn.execute(text(
                    "SELECT column_name FROM information_schema.columns "
                    "WHERE table_name = 'persone' AND column_name = 'sesso'"
                ))
                if result.fetchone() is None:
                    conn.execute(text(
                        "ALTER TABLE persone ADD COLUMN sesso VARCHAR(1)"
                    ))
                    conn.commit()
                    print("Migration: Added sesso to persone")
            except Exception as e:
                print(f"Migration warning (persone sesso): {e}")
                conn.rollback()

            # Add is_misto to gruppi
            try:
                result = conn.execute(text(
                    "SELECT column_name FROM information_schema.columns "
                    "WHERE table_name = 'gruppi' AND column_name = 'is_misto'"
                ))
                if result.fetchone() is None:
                    conn.execute(text("ALTER TABLE gruppi ADD COLUMN is_misto BOOLEAN DEFAULT FALSE"))
                    conn.commit()
                    print("Migration: Added is_misto to gruppi")
            except Exception as e:
                print(f"Migration warning (is_misto): {e}")
                conn.rollback()

            # Create default 1°Gruppo for active categories missing it
            try:
                cats = conn.execute(text("""
                    SELECT c.id, c.societa_id FROM categorie c
                    WHERE c.is_portieri = 0 AND c.is_archiviata = 0
                    AND NOT EXISTS (
                        SELECT 1 FROM gruppi g
                        WHERE g.categoria_id = c.id AND g.nome LIKE '%°Gruppo'
                    )
                """)).fetchall()
                created = 0
                for cat in cats:
                    try:
                        conn.execute(text("""
                            INSERT INTO gruppi (nome, categoria_id, societa_id, is_misto)
                            VALUES ('1°Gruppo', :cid, :sid, FALSE)
                        """), {"cid": cat.id, "sid": cat.societa_id})
                        created += 1
                    except Exception:
                        pass
                conn.commit()
                print(f"Migration: Created default 1°Gruppo for {created} categories")
            except Exception as e:
                print(f"Migration warning (default groups): {e}")
                conn.rollback()

            # Cleanup duplicate 1°Gruppo per category (keep lowest id)
            try:
                deleted = conn.execute(text("""
                    DELETE FROM gruppi WHERE id NOT IN (
                        SELECT MIN(id) FROM gruppi
                        WHERE nome LIKE '%°Gruppo'
                        GROUP BY categoria_id, nome
                    ) AND id IN (
                        SELECT g.id FROM gruppi g
                        WHERE EXISTS (
                            SELECT 1 FROM gruppi g2
                            WHERE g2.categoria_id = g.categoria_id
                            AND g2.nome = g.nome
                            AND g2.id < g.id
                        )
                    )
                """)).rowcount
                conn.commit()
                if deleted:
                    print(f"Migration: Cleaned up {deleted} duplicate groups")
            except Exception as e:
                print(f"Migration warning (cleanup duplicate groups): {e}")
                conn.rollback()

            # Create liste_torneo tables
            try:
                conn.execute(text("""
                    CREATE TABLE IF NOT EXISTS liste_torneo (
                        id SERIAL PRIMARY KEY,
                        nome VARCHAR(100) NOT NULL,
                        categoria_id INTEGER NOT NULL REFERENCES categorie(id),
                        societa_id INTEGER NOT NULL REFERENCES societa(id),
                        creato_il TIMESTAMP DEFAULT NOW()
                    )
                """))
                conn.execute(text("""
                    CREATE TABLE IF NOT EXISTS liste_torneo_giocatori (
                        id SERIAL PRIMARY KEY,
                        lista_id INTEGER NOT NULL REFERENCES liste_torneo(id) ON DELETE CASCADE,
                        persona_id INTEGER NOT NULL REFERENCES persone(id),
                        ordine INTEGER DEFAULT 0
                    )
                """))
                conn.commit()
                print("Migration: Created liste_torneo tables")
            except Exception as e:
                print(f"Migration warning (liste_torneo): {e}")
                conn.rollback()

            try:
                result = conn.execute(text(
                    "SELECT column_name FROM information_schema.columns "
                    "WHERE table_name = 'convocazioni' AND column_name = 'esclusioni'"
                ))
                if result.fetchone() is None:
                    conn.execute(text(
                        "ALTER TABLE convocazioni ADD COLUMN esclusioni JSONB DEFAULT '[]'"
                    ))
                    conn.commit()
                    print("Migration: Added esclusioni to convocazioni")
            except Exception as e:
                print(f"Migration warning (esclusioni): {e}")
                conn.rollback()

            try:
                result = conn.execute(text(
                    "SELECT constraint_name FROM information_schema.table_constraints "
                    "WHERE table_name = 'registro' AND constraint_name = 'uq_registro'"
                ))
                if result.fetchone() is None:
                    conn.execute(text("""
                        DELETE FROM registro a USING registro b
                        WHERE a.id > b.id
                          AND a.persona_id = b.persona_id
                          AND a.data = b.data
                          AND a.categoria_id IS NOT DISTINCT FROM b.categoria_id
                    """))
                    conn.execute(text("""
                        ALTER TABLE registro ADD CONSTRAINT uq_registro UNIQUE (persona_id, data, categoria_id)
                    """))
                    conn.commit()
                    print("Migration: Added UNIQUE constraint uq_registro")
            except Exception as e:
                print(f"Migration warning (uq_registro): {e}")
                conn.rollback()

            try:
                result = conn.execute(text(
                    "SELECT constraint_name FROM information_schema.table_constraints "
                    "WHERE table_name = 'presenze_allenatori' AND constraint_name = 'uq_presenze_allenatori'"
                ))
                if result.fetchone() is None:
                    conn.execute(text("""
                        DELETE FROM presenze_allenatori a USING presenze_allenatori b
                        WHERE a.id > b.id
                          AND a.utente_id = b.utente_id
                          AND a.data = b.data
                    """))
                    conn.execute(text("""
                        ALTER TABLE presenze_allenatori ADD CONSTRAINT uq_presenze_allenatori UNIQUE (utente_id, data)
                    """))
                    conn.commit()
                    print("Migration: Added UNIQUE constraint uq_presenze_allenatori")
            except Exception as e:
                print(f"Migration warning (uq_presenze_allenatori): {e}")
                conn.rollback()

            try:
                legacy_fk = conn.execute(text(
                    "SELECT conname FROM pg_constraint "
                    "WHERE conrelid = 'presenze_allenatori'::regclass "
                    "AND confrelid = to_regclass('allenatori') "
                    "AND contype = 'f'"
                )).fetchone()
                if legacy_fk:
                    conn.execute(text(f"ALTER TABLE presenze_allenatori DROP CONSTRAINT IF EXISTS {legacy_fk[0]}"))
                    conn.commit()
                    print(f"Migration: Dropped legacy FK {legacy_fk[0]} on presenze_allenatori")
            except Exception as e:
                print(f"Migration warning (presenze_allenatori legacy FK): {e}")
                conn.rollback()

            try:
                utente_fk = conn.execute(text(
                    "SELECT 1 FROM pg_constraint "
                    "WHERE conrelid = 'presenze_allenatori'::regclass "
                    "AND confrelid = to_regclass('utenti') "
                    "AND contype = 'f'"
                )).fetchone()
                if utente_fk is None:
                    conn.execute(text("""
                        DELETE FROM presenze_allenatori p
                        WHERE NOT EXISTS (SELECT 1 FROM utenti u WHERE u.id = p.utente_id)
                    """))
                    conn.execute(text("""
                        ALTER TABLE presenze_allenatori
                        ADD CONSTRAINT presenze_allenatori_utente_id_fkey
                        FOREIGN KEY (utente_id) REFERENCES utenti(id)
                    """))
                    conn.commit()
                    print("Migration: Added FK presenze_allenatori.utente_id -> utenti.id")
            except Exception as e:
                print(f"Migration warning (presenze_allenatori utente FK): {e}")
                conn.rollback()

            try:
                dt1 = conn.execute(text(
                    "SELECT data_type FROM information_schema.columns "
                    "WHERE table_name = 'allenamenti_esercizio' AND column_name = 'campo_con_righe'"
                )).scalar()
                if dt1 == 'boolean':
                    conn.execute(text("""
                        ALTER TABLE allenamenti_esercizio ALTER COLUMN campo_con_righe TYPE VARCHAR(10)
                            USING CASE WHEN campo_con_righe IS TRUE THEN 'full' ELSE 'blank' END
                    """))
                    conn.execute(text("""
                        ALTER TABLE allenamenti_esercizio ALTER COLUMN campo_con_righe SET DEFAULT 'full'
                    """))
                    conn.commit()

                dt2 = conn.execute(text(
                    "SELECT data_type FROM information_schema.columns "
                    "WHERE table_name = 'catalogo_esercizi' AND column_name = 'campo_con_righe'"
                )).scalar()
                if dt2 == 'boolean':
                    conn.execute(text("""
                        ALTER TABLE catalogo_esercizi ALTER COLUMN campo_con_righe TYPE VARCHAR(10)
                            USING CASE WHEN campo_con_righe IS TRUE THEN 'full' ELSE 'blank' END
                    """))
                    conn.execute(text("""
                        ALTER TABLE catalogo_esercizi ALTER COLUMN campo_con_righe SET DEFAULT 'full'
                    """))
                    conn.commit()
            except Exception as e:
                print(f"Migration warning (campo_con_righe): {e}")
                conn.rollback()

            try:
                result = conn.execute(text(
                    "SELECT column_name FROM information_schema.columns "
                    "WHERE table_name = 'allenatori' AND column_name = 'societa_id'"
                ))
                if result.fetchone() is None:
                    conn.execute(text(
                        "ALTER TABLE allenatori ADD COLUMN societa_id INTEGER REFERENCES societa(id)"
                    ))
                    conn.commit()
                    print("Migration: Added societa_id to allenatori")
            except Exception as e:
                print(f"Migration warning (allenatori societa_id): {e}")
                conn.rollback()

            # Tabella inviti per Google OAuth
            try:
                conn.execute(text("""
                    CREATE TABLE IF NOT EXISTS inviti (
                        id SERIAL PRIMARY KEY,
                        email VARCHAR(200) NOT NULL,
                        societa_id INTEGER NOT NULL REFERENCES societa(id),
                        ruolo VARCHAR(20) NOT NULL,
                        token VARCHAR(100) UNIQUE NOT NULL,
                        creato_il TIMESTAMP DEFAULT NOW(),
                        scade TIMESTAMP NOT NULL,
                        usato BOOLEAN DEFAULT FALSE
                    )
                """))
                conn.commit()
                print("Migration: Created inviti table")
            except Exception as e:
                print(f"Migration warning (inviti): {e}")
                conn.rollback()

            # Rendi password_hash nullable per utenti Google OAuth
            try:
                conn.execute(text("ALTER TABLE utenti ALTER COLUMN password_hash DROP NOT NULL"))
                conn.commit()
                print("Migration: password_hash nullable for Google OAuth users")
            except Exception as e:
                print(f"Migration warning (password_hash nullable): {e}")
                conn.rollback()

            # Aggiungi google_sub per bind con l'identità Google
            try:
                conn.execute(text("ALTER TABLE utenti ADD COLUMN IF NOT EXISTS google_sub VARCHAR(255)"))
                conn.commit()
                print("Migration: Added google_sub column to utenti")
            except Exception as e:
                print(f"Migration warning (google_sub): {e}")
                conn.rollback()

            # Normalizza google_sub vuoto in NULL per evitare match errati
            try:
                conn.execute(text("UPDATE utenti SET google_sub = NULL WHERE google_sub = ''"))
                conn.commit()
            except Exception as e:
                print(f"Migration warning (google_sub normalize): {e}")
                conn.rollback()

            # Password temporanee: chi riceve un reset deve cambiarla prima di usare l'app
            try:
                conn.execute(text(
                    "ALTER TABLE utenti ADD COLUMN IF NOT EXISTS deve_cambiare_password "
                    "BOOLEAN NOT NULL DEFAULT FALSE"
                ))
                conn.commit()
                print("Migration: Added deve_cambiare_password column to utenti")
            except Exception as e:
                print(f"Migration warning (deve_cambiare_password): {e}")
                conn.rollback()

            # Gli account senza password_hash non hanno mai avuto una via locale: se qualcuno
            # ne avesse una con il flag gia' attivo la si toglie, perche' il flag senza
            # password non vuol dire niente e lasciarlo vero bloccherebbe l'accesso Google.
            try:
                conn.execute(text(
                    "UPDATE utenti SET deve_cambiare_password = FALSE WHERE password_hash IS NULL"
                ))
                conn.commit()
            except Exception as e:
                print(f"Migration warning (deve_cambiare_password normalize): {e}")
                conn.rollback()

            # Consolidate portiere attendance into the active Portieri category
            try:
                rows = conn.execute(text("""
                    SELECT r.id AS home_id,
                           r.persona_id,
                           r.data,
                           r.codice AS home_codice,
                           r.societa_id,
                           pc.id AS portieri_cat_id,
                           pr.id AS portieri_id
                    FROM registro r
                    JOIN persone p ON p.id = r.persona_id
                    JOIN gruppi g ON g.id = p.gruppo_id AND LOWER(g.nome) = 'portieri'
                    JOIN categorie hc ON hc.id = r.categoria_id AND hc.is_portieri = 0
                    JOIN categorie pc ON pc.is_portieri = 1
                                      AND pc.is_archiviata = 0
                                      AND pc.societa_id = COALESCE(r.societa_id, hc.societa_id)
                    LEFT JOIN registro pr ON pr.persona_id = r.persona_id
                                         AND pr.data = r.data
                                         AND pr.categoria_id = pc.id
                    WHERE hc.is_archiviata = 0
                    ORDER BY r.id
                """)).fetchall()
                moved = 0
                for row in rows:
                    if row.portieri_id is None:
                        conn.execute(text("""
                            INSERT INTO registro (societa_id, persona_id, data, codice, categoria_id)
                            VALUES (:sid, :pid, :data, :codice, :cid)
                            ON CONFLICT (persona_id, data, categoria_id) DO UPDATE
                            SET codice = EXCLUDED.codice,
                                societa_id = EXCLUDED.societa_id
                        """), {
                            "sid": row.societa_id,
                            "pid": row.persona_id,
                            "data": row.data,
                            "codice": row.home_codice,
                            "cid": row.portieri_cat_id
                        })
                    else:
                        conn.execute(text("""
                            UPDATE registro
                            SET codice = :codice,
                                societa_id = :sid
                            WHERE id = :id
                        """), {
                            "codice": row.home_codice,
                            "sid": row.societa_id,
                            "id": row.portieri_id
                        })
                    conn.execute(text("DELETE FROM registro WHERE id = :id"), {"id": row.home_id})
                    moved += 1
                conn.commit()
                if moved:
                    print(f"Migration: Consolidated {moved} portiere registro rows into Portieri category")
            except Exception as e:
                print(f"Migration warning (portiere registro consolidation): {e}")
                conn.rollback()

            # Multi-allenatori per gara di convocazione
            try:
                result = conn.execute(text(
                    "SELECT column_name FROM information_schema.columns "
                    "WHERE table_name = 'convocazione_gare' AND column_name = 'allenatori'"
                ))
                if result.fetchone() is None:
                    conn.execute(text("ALTER TABLE convocazione_gare ADD COLUMN allenatori JSONB"))
                    conn.commit()
                    print("Migration: Added allenatori to convocazione_gare")
            except Exception as e:
                print(f"Migration warning (convocazione_gare allenatori): {e}")
                conn.rollback()

            try:
                result = conn.execute(text(
                    "SELECT column_name FROM information_schema.columns "
                    "WHERE table_name = 'convocazione_gare' AND column_name = 'partita_id'"
                ))
                if result.fetchone() is None:
                    conn.execute(text("ALTER TABLE convocazione_gare ADD COLUMN partita_id INTEGER REFERENCES partite(id) ON DELETE SET NULL"))
                    conn.commit()
                    print("Migration: Added partita_id to convocazione_gare")
            except Exception as e:
                print(f"Migration warning (convocazione_gare partita_id): {e}")
                conn.rollback()

            try:
                result = conn.execute(text(
                    "SELECT column_name FROM information_schema.columns "
                    "WHERE table_name = 'convocazioni' AND column_name = 'weekend_id'"
                ))
                if result.fetchone() is None:
                    conn.execute(text("ALTER TABLE convocazioni ADD COLUMN weekend_id INTEGER REFERENCES weekend(id) ON DELETE SET NULL"))
                    conn.commit()
                    print("Migration: Added weekend_id to convocazioni")
            except Exception as e:
                print(f"Migration warning (convocazioni weekend_id): {e}")
                conn.rollback()

            # Sincronizzazione retroattiva: collega convocazioni esistenti a weekend e gare a partite
            try:
                conn.execute(text("""
                    UPDATE convocazioni c
                    SET weekend_id = w.id
                    FROM weekend w
                    WHERE c.weekend_id IS NULL
                      AND c.societa_id = w.societa_id
                      AND c.data_inizio >= w.data_inizio AND c.data_inizio <= w.data_fine
                """))
                conn.execute(text("""
                    UPDATE convocazione_gare cg
                    SET partita_id = p.id
                    FROM convocazioni c, partite p
                    WHERE cg.convocazione_id = c.id
                      AND cg.partita_id IS NULL
                      AND c.categoria_id = p.categoria_id
                      AND (cg.data = p.data_partite OR (cg.data IS NULL AND c.data_inizio = p.data_partite))
                """))
                conn.commit()
                print("Migration: Retroactively linked convocazioni to weekend and partite")
            except Exception as e:
                print(f"Migration warning (retroactive sync): {e}")
                conn.rollback()

            # Pulizia partite orfane (partite con weekend_id inesistente) e vincolo FK con ON DELETE CASCADE
            try:
                conn.execute(text("""
                    DELETE FROM partite 
                    WHERE weekend_id IS NOT NULL 
                      AND weekend_id NOT IN (SELECT id FROM weekend);
                """))
                conn.commit()
                print("Migration: Cleaned up orphaned partite")
            except Exception as e:
                print(f"Migration warning (clean orphaned partite): {e}")
                conn.rollback()

            try:
                result = conn.execute(text("""
                    SELECT constraint_name 
                    FROM information_schema.table_constraints 
                    WHERE table_name = 'partite' AND constraint_name = 'partite_weekend_id_fkey'
                """))
                if result.fetchone() is None:
                    conn.execute(text("""
                        ALTER TABLE partite 
                        ADD CONSTRAINT partite_weekend_id_fkey 
                        FOREIGN KEY (weekend_id) REFERENCES weekend(id) ON DELETE CASCADE
                    """))
                    conn.commit()
                    print("Migration: Added FK constraint partite_weekend_id_fkey")
            except Exception as e:
                print(f"Migration warning (partite_weekend_id_fkey): {e}")
                conn.rollback()

            try:
                result = conn.execute(text(
                    "SELECT column_name FROM information_schema.columns "
                    "WHERE table_name = 'persone' AND column_name = 'pagamenti_in_regola'"
                ))
                if result.fetchone() is None:
                    conn.execute(text(
                        "ALTER TABLE persone ADD COLUMN pagamenti_in_regola BOOLEAN DEFAULT TRUE"
                    ))
                    conn.commit()
                    print("Migration: Added pagamenti_in_regola to persone")
            except Exception as e:
                print(f"Migration warning (persone pagamenti_in_regola): {e}")
                conn.rollback()

            # Scouting: segnalazioni e giocatori avversari
            try:
                conn.execute(text("""
                    CREATE TABLE IF NOT EXISTS scouting_segnalazioni (
                        id SERIAL PRIMARY KEY,
                        societa_id INTEGER REFERENCES societa(id),
                        categoria_id INTEGER REFERENCES categorie(id) ON DELETE CASCADE,
                        convocazione_id INTEGER REFERENCES convocazioni(id) ON DELETE SET NULL,
                        gara_id INTEGER REFERENCES convocazione_gare(id) ON DELETE SET NULL,
                        autore_id INTEGER REFERENCES utenti(id),
                        titolo VARCHAR(200),
                        data_osservazione DATE,
                        squadra_avversaria VARCHAR(100),
                        note TEXT,
                        stato VARCHAR(20) DEFAULT 'inviata',
                        creato_il TIMESTAMP,
                        aggiornato_il TIMESTAMP
                    )
                """))
                conn.execute(text("CREATE INDEX IF NOT EXISTS idx_scouting_segnalazioni_societa ON scouting_segnalazioni(societa_id)"))
                conn.execute(text("CREATE INDEX IF NOT EXISTS idx_scouting_segnalazioni_categoria ON scouting_segnalazioni(categoria_id)"))
                conn.execute(text("CREATE INDEX IF NOT EXISTS idx_scouting_segnalazioni_autore ON scouting_segnalazioni(autore_id)"))
                conn.commit()
                print("Migration: Ensured scouting_segnalazioni table")
            except Exception as e:
                print(f"Migration warning (scouting_segnalazioni): {e}")
                conn.rollback()

            try:
                conn.execute(text("""
                    CREATE TABLE IF NOT EXISTS scouting_giocatori (
                        id SERIAL PRIMARY KEY,
                        segnalazione_id INTEGER REFERENCES scouting_segnalazioni(id) ON DELETE CASCADE,
                        nome VARCHAR(100),
                        cognome VARCHAR(100),
                        squadra VARCHAR(100),
                        ruolo VARCHAR(50),
                        numero_maglia INTEGER,
                        ordine INTEGER DEFAULT 0,
                        tecnica INTEGER,
                        velocita INTEGER,
                        resistenza INTEGER,
                        attitudine INTEGER,
                        posizione INTEGER,
                        gioco_di_testa INTEGER,
                        tiro INTEGER,
                        passaggio INTEGER,
                        dribbling INTEGER,
                        disciplina INTEGER,
                        note TEXT,
                        valutato_il TIMESTAMP
                    )
                """))
                conn.execute(text("CREATE INDEX IF NOT EXISTS idx_scouting_giocatori_segnalazione ON scouting_giocatori(segnalazione_id)"))
                conn.commit()
                print("Migration: Ensured scouting_giocatori table")
            except Exception as e:
                print(f"Migration warning (scouting_giocatori): {e}")
                conn.rollback()

            try:
                conn.execute(text("ALTER TABLE inviti ADD COLUMN IF NOT EXISTS categoria_id INTEGER REFERENCES categorie(id) ON DELETE SET NULL"))
                conn.commit()
                print("Migration: Added categoria_id to inviti")
            except Exception as e:
                print(f"Migration warning (inviti categoria_id): {e}")
                conn.rollback()

            # Performance indexes on core tables
            try:
                conn.execute(text("CREATE INDEX IF NOT EXISTS idx_persone_categoria_soc ON persone(categoria_id, societa_id)"))
                conn.execute(text("CREATE INDEX IF NOT EXISTS idx_registro_cat_data ON registro(categoria_id, data)"))
                conn.execute(text("CREATE INDEX IF NOT EXISTS idx_partite_cat_soc_data ON partite(categoria_id, societa_id, data_partite)"))
                conn.execute(text("CREATE INDEX IF NOT EXISTS idx_schede_cat_soc_data ON schede_allenamento(categoria_id, societa_id, data)"))
                conn.execute(text("CREATE INDEX IF NOT EXISTS idx_infortuni_soc_attivi ON infortuni(societa_id, data_fine)"))
                conn.execute(text("CREATE INDEX IF NOT EXISTS idx_convocazioni_cat_soc ON convocazioni(categoria_id, societa_id)"))
                conn.execute(text("CREATE INDEX IF NOT EXISTS idx_convocazione_gare_cid ON convocazione_gare(convocazione_id)"))
                conn.execute(text("CREATE INDEX IF NOT EXISTS idx_convocazione_giocatori_gid ON convocazione_giocatori(gara_id)"))
                conn.execute(text("CREATE INDEX IF NOT EXISTS idx_utente_categorie_uid_cid ON utente_categorie(utente_id, categoria_id)"))
                conn.execute(text("CREATE INDEX IF NOT EXISTS idx_campi_assegnazioni_soc_data ON campi_assegnazioni(societa_id, data)"))
                conn.execute(text("CREATE INDEX IF NOT EXISTS idx_spogliatoi_assegnazioni_soc_data ON spogliatoi_assegnazioni(societa_id, data)"))
                conn.commit()
                print("Migration: Created performance indexes on core tables")
            except Exception as e:
                print(f"Migration warning (performance indexes): {e}")
                conn.rollback()

            try:
                conn.execute(text("ALTER TABLE persone ADD COLUMN IF NOT EXISTS tel_ragazzo VARCHAR(255)"))
                conn.execute(text("ALTER TABLE persone ADD COLUMN IF NOT EXISTS tel_nonni VARCHAR(255)"))
                conn.execute(text("ALTER TABLE persone ADD COLUMN IF NOT EXISTS societa_provenienza VARCHAR(100)"))
                conn.execute(text("ALTER TABLE persone ADD COLUMN IF NOT EXISTS scadenza_certificato_2 DATE"))
                conn.execute(text("ALTER TABLE persone ADD COLUMN IF NOT EXISTS ricevuta_preiscrizione VARCHAR(50)"))
                conn.execute(text("ALTER TABLE persone ADD COLUMN IF NOT EXISTS ricevuta_iscrizione VARCHAR(50)"))
                conn.execute(text("ALTER TABLE persone ADD COLUMN IF NOT EXISTS ricevuta_saldo VARCHAR(50)"))
                conn.execute(text("ALTER TABLE persone ADD COLUMN IF NOT EXISTS safeguarding_accettato BOOLEAN DEFAULT FALSE"))
                conn.execute(text("ALTER TABLE persone ADD COLUMN IF NOT EXISTS regole_accettate BOOLEAN DEFAULT FALSE"))
                conn.execute(text("ALTER TABLE persone ADD COLUMN IF NOT EXISTS dotazione_materiale JSONB DEFAULT '{}'::jsonb"))
                conn.commit()
                print("Migration: Added registration sheet columns to persone")
            except Exception as e:
                print(f"Migration warning (persone registration columns): {e}")
                conn.rollback()

            try:
                conn.execute(text("ALTER TABLE partite ADD COLUMN IF NOT EXISTS livello VARCHAR(50)"))
                conn.commit()
                print("Migration: Added livello to partite")
            except Exception as e:
                print(f"Migration warning (partite livello): {e}")
                conn.rollback()

            try:
                conn.execute(text("ALTER TABLE partite ADD COLUMN IF NOT EXISTS mister_manuale VARCHAR(100)"))
                conn.commit()
                print("Migration: Added mister_manuale to partite")
            except Exception as e:
                print(f"Migration warning (partite mister_manuale): {e}")
                conn.rollback()

            try:
                conn.execute(text("ALTER TABLE spogliatoi_assegnazioni ADD COLUMN IF NOT EXISTS partita_id INTEGER REFERENCES partite(id) ON DELETE CASCADE"))
                conn.execute(text("ALTER TABLE campi_assegnazioni ADD COLUMN IF NOT EXISTS partita_id INTEGER REFERENCES partite(id) ON DELETE CASCADE"))
                conn.commit()
                print("Migration: Added partita_id to spogliatoi_assegnazioni and campi_assegnazioni")
            except Exception as e:
                print(f"Migration warning (partita_id in assegnazioni): {e}")
                conn.rollback()

            # Backfill missing societa_id across core tables for multi-tenant data consistency
            try:
                conn.execute(text("""
                    UPDATE persone p SET societa_id = c.societa_id 
                    FROM categorie c 
                    WHERE p.societa_id IS NULL AND p.categoria_id = c.id AND c.societa_id IS NOT NULL;
                """))
                conn.execute(text("""
                    UPDATE partite p SET societa_id = c.societa_id 
                    FROM categorie c 
                    WHERE p.societa_id IS NULL AND p.categoria_id = c.id AND c.societa_id IS NOT NULL;
                """))
                conn.execute(text("""
                    UPDATE convocazioni cv SET societa_id = c.societa_id 
                    FROM categorie c 
                    WHERE cv.societa_id IS NULL AND cv.categoria_id = c.id AND c.societa_id IS NOT NULL;
                """))
                conn.execute(text("""
                    UPDATE infortuni i SET societa_id = p.societa_id 
                    FROM persone p 
                    WHERE i.societa_id IS NULL AND i.persona_id = p.id AND p.societa_id IS NOT NULL;
                """))
                conn.execute(text("""
                    UPDATE gruppi g SET societa_id = c.societa_id 
                    FROM categorie c 
                    WHERE g.societa_id IS NULL AND g.categoria_id = c.id AND c.societa_id IS NOT NULL;
                """))
                conn.execute(text("""
                    UPDATE schede_allenamento s SET societa_id = c.societa_id 
                    FROM categorie c 
                    WHERE s.societa_id IS NULL AND s.categoria_id = c.id AND c.societa_id IS NOT NULL;
                """))
                conn.execute(text("""
                    UPDATE planning_eventi pe SET societa_id = c.societa_id 
                    FROM categorie c 
                    WHERE pe.societa_id IS NULL AND pe.categoria_id = c.id AND c.societa_id IS NOT NULL;
                """))
                conn.execute(text("""
                    UPDATE presenze_allenatori pa SET societa_id = u.societa_id 
                    FROM utenti u 
                    WHERE pa.societa_id IS NULL AND pa.utente_id = u.id AND u.societa_id IS NOT NULL;
                """))
                conn.commit()
                print("Migration: Backfilled missing societa_id across core tables")
            except Exception as e:
                print(f"Migration warning (backfill missing societa_id): {e}")
                conn.rollback()

            # Tabella campi_sportivi per memorizzazione indirizzi campi da gioco
            try:
                conn.execute(text("""
                    CREATE TABLE IF NOT EXISTS campi_sportivi (
                        id SERIAL PRIMARY KEY,
                        societa_id INTEGER REFERENCES societa(id) ON DELETE CASCADE,
                        nome VARCHAR(150) NOT NULL,
                        indirizzo VARCHAR(255),
                        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                        CONSTRAINT uq_campi_sportivi_soc_nome UNIQUE (societa_id, nome)
                    );
                """))
                conn.commit()
                print("Migration: Created campi_sportivi table")
            except Exception as e:
                print(f"Migration warning (create campi_sportivi table): {e}")
                conn.rollback()

            try:
                conn.execute(text("""
                    INSERT INTO campi_sportivi (societa_id, nome, indirizzo)
                    SELECT DISTINCT ON (p.societa_id, TRIM(p.campo))
                        p.societa_id,
                        TRIM(p.campo) AS nome,
                        TRIM(p.indirizzo) AS indirizzo
                    FROM partite p
                    WHERE p.campo IS NOT NULL AND TRIM(p.campo) != ''
                      AND p.indirizzo IS NOT NULL AND TRIM(p.indirizzo) != ''
                      AND p.societa_id IS NOT NULL
                    ORDER BY p.societa_id, TRIM(p.campo), LENGTH(TRIM(p.indirizzo)) DESC, p.id DESC
                    ON CONFLICT (societa_id, nome) DO UPDATE 
                    SET indirizzo = EXCLUDED.indirizzo 
                    WHERE (campi_sportivi.indirizzo IS NULL OR TRIM(campi_sportivi.indirizzo) = '')
                      AND EXCLUDED.indirizzo IS NOT NULL AND TRIM(EXCLUDED.indirizzo) != '';
                """))
                conn.commit()

                conn.execute(text("""
                    INSERT INTO campi_sportivi (societa_id, nome, indirizzo)
                    SELECT DISTINCT ON (c.societa_id, TRIM(cg.campo))
                        c.societa_id,
                        TRIM(cg.campo) AS nome,
                        TRIM(cg.indirizzo) AS indirizzo
                    FROM convocazione_gare cg
                    JOIN convocazioni c ON cg.convocazione_id = c.id
                    WHERE cg.campo IS NOT NULL AND TRIM(cg.campo) != ''
                      AND cg.indirizzo IS NOT NULL AND TRIM(cg.indirizzo) != ''
                      AND c.societa_id IS NOT NULL
                    ORDER BY c.societa_id, TRIM(cg.campo), LENGTH(TRIM(cg.indirizzo)) DESC, cg.id DESC
                    ON CONFLICT (societa_id, nome) DO UPDATE 
                    SET indirizzo = EXCLUDED.indirizzo 
                    WHERE (campi_sportivi.indirizzo IS NULL OR TRIM(campi_sportivi.indirizzo) = '')
                      AND EXCLUDED.indirizzo IS NOT NULL AND TRIM(EXCLUDED.indirizzo) != '';
                """))
                conn.commit()
                print("Migration: Populated campi_sportivi table")
            except Exception as e:
                print(f"Migration warning (populate campi_sportivi table): {e}")
                conn.rollback()

            try:
                conn.execute(text("ALTER TABLE convocazione_gare ADD COLUMN IF NOT EXISTS livello VARCHAR(50)"))
                conn.commit()
                print("Migration: Added livello to convocazione_gare")
            except Exception as e:
                print(f"Migration warning (convocazione_gare livello): {e}")
                conn.rollback()

            try:
                # Token di possesso per il form d'iscrizione pubblico. Prima l'unica "prova" era
                # l'ID della persona nell'URL (/form-iscrizione?id=123): essendo sequenziale,
                # chiunque da internet leggeva e sovrascriveva anagrafiche, indirizzi, email e
                # anamnesi di qualsiasi tesserato. Ora serve un token casuale con scadenza.
                conn.execute(text("ALTER TABLE persone ADD COLUMN IF NOT EXISTS public_token VARCHAR(64)"))
                conn.execute(text("ALTER TABLE persone ADD COLUMN IF NOT EXISTS public_token_scadenza TIMESTAMP"))
                conn.execute(text("CREATE UNIQUE INDEX IF NOT EXISTS ix_persone_public_token ON persone(public_token) WHERE public_token IS NOT NULL"))
                conn.commit()
                print("Migration: Added public_token to persone")
            except Exception as e:
                print(f"Migration warning (persone public_token): {e}")
                conn.rollback()

            try:
                # Contatore dei tentativi di login per username. Il limiter slowapi conta per IP,
                # ma openresty sul router accorpa X-Forwarded-For invece di sostituirlo: chi attacca
                # si attribuisce un IP diverso a ogni richiesta e il conteggio non lo ferma. Qui si
                # conta sull'username, che chi prova a indovinare una password non puo' cambiare.
                # Vedi core/login_guard.py.
                conn.execute(text("""
                    CREATE TABLE IF NOT EXISTS login_bloccaggi (
                        chiave TEXT PRIMARY KEY,
                        tentativi INTEGER NOT NULL DEFAULT 0,
                        primo_tentativo TIMESTAMP WITH TIME ZONE,
                        ultimo_tentativo TIMESTAMP WITH TIME ZONE,
                        bloccato_sino TIMESTAMP WITH TIME ZONE
                    )
                """))
                conn.execute(text("CREATE INDEX IF NOT EXISTS ix_login_bloccaggi_bloccato ON login_bloccaggi(bloccato_sino)"))
                conn.commit()
                print("Migration: Created login_bloccaggi")
            except Exception as e:
                print(f"Migration warning (login_bloccaggi): {e}")
                conn.rollback()

            # ---- Tornei (Natale, Pasqua, tornei di stagione) con calendario ----
            # L'ordine conta: liste_torneo.torneo_id ha una FK verso tornei, quindi le due
            # tabelle qui sotto devono esistere prima di aggiungere quella colonna.
            try:
                conn.execute(text("""
                    CREATE TABLE IF NOT EXISTS tornei (
                        id SERIAL PRIMARY KEY,
                        societa_id INTEGER NOT NULL REFERENCES societa(id),
                        categoria_id INTEGER NOT NULL REFERENCES categorie(id),
                        nome VARCHAR(120) NOT NULL,
                        data_inizio DATE,
                        data_fine DATE,
                        luogo VARCHAR(200),
                        organizzatore VARCHAR(120),
                        descrizione TEXT,
                        creato_da INTEGER,
                        creato_il TIMESTAMP
                    )
                """))
                conn.execute(text("CREATE INDEX IF NOT EXISTS ix_tornei_societa_categoria ON tornei(societa_id, categoria_id)"))
                conn.commit()
                print("Migration: Created tornei")
            except Exception as e:
                print(f"Migration warning (tornei): {e}")
                conn.rollback()

            try:
                conn.execute(text("""
                    CREATE TABLE IF NOT EXISTS tornei_gare (
                        id SERIAL PRIMARY KEY,
                        torneo_id INTEGER NOT NULL REFERENCES tornei(id) ON DELETE CASCADE,
                        numero INTEGER,
                        avversario VARCHAR(120),
                        data DATE,
                        ora VARCHAR(20),
                        ora_appuntamento VARCHAR(20),
                        campo VARCHAR(120),
                        indirizzo VARCHAR(200),
                        note TEXT
                    )
                """))
                conn.execute(text("CREATE INDEX IF NOT EXISTS ix_tornei_gare_torneo ON tornei_gare(torneo_id)"))
                conn.commit()
                print("Migration: Created tornei_gare")
            except Exception as e:
                print(f"Migration warning (tornei_gare): {e}")
                conn.rollback()

            try:
                conn.execute(text(
                    "ALTER TABLE liste_torneo ADD COLUMN IF NOT EXISTS torneo_id INTEGER "
                    "REFERENCES tornei(id) ON DELETE SET NULL"
                ))
                # QUI prima c'era anche `CREATE UNIQUE INDEX ux_liste_torneo_torneo ON
                # liste_torneo(torneo_id)`, l'idea vecchia di "un torneo produce una sola lista".
                # Non va piu' creata qui, per due motivi. Il primo e' il modello: il vincolo giusto e'
                # (torneo_id, categoria_id) e lo crea il blocco sotto, che infatti questo indice lo
                # DROPPA subito dopo averlo creato. Il secondo e' concreto: su PROD "WINTER CUP" ha
                # QUATTRO fogli, uno per categoria iscritta, quindi questa CREATE falliva
                # UniqueViolation a OGNI avvio, stampando un warning che sembra un guasto grosso e
                # invece e' rumore. Peggio: la CREATE fallita finiva nello stesso try della ADD
                # COLUMN, e il `conn.rollback()` di quel try si sarebbe portato via anche la colonna
                # appena aggiunta (oggi non si vede perche' la colonna esiste gia').
                conn.commit()
                print("Migration: Added liste_torneo.torneo_id")
            except Exception as e:
                print(f"Migration warning (liste_torneo.torneo_id): {e}")
                conn.rollback()

            # La FK liste_torneo.torneo_id -> tornei nasce dalla REFERENCES inline del blocco sopra,
            # che pero' e' "ADD COLUMN IF NOT EXISTS": se la colonna esiste gia' l'intera istruzione
            # e' un no-op e la FK non viene ricreata. Non e' teoria: droppare tornei con CASCADE
            # (da cui dipende liste_torneo_torneo_id_fkey) si porta via il vincolo e il blocco
            # sopra non lo rimette su, lasciando la colonna orfana senza che nessuno se ne accorga.
            # ADD CONSTRAINT non ha IF NOT EXISTS, quindi prima si guarda se manca.
            try:
                # Join su pg_class invece di 'tornei'::regclass: risolvere il regclass di una tabella
                # che non esiste fa UndefinedTable. Qui tornei c'e' gia' (create_all o i blocchi
                # sopra l'hanno creata), ma se uno di quei blocchi fallisse questo non deve
                # diventarne un secondo errore incatenato: la join semplicemente non trova righe.
                manca = conn.execute(text("""
                    SELECT count(*) FROM pg_constraint c
                    JOIN pg_class ct ON ct.oid = c.conrelid
                    JOIN pg_class cf ON cf.oid = c.confrelid
                    WHERE c.contype = 'f'
                      AND ct.relname = 'liste_torneo'
                      AND cf.relname = 'tornei'
                """)).scalar()
                if not manca:
                    conn.execute(text(
                        "ALTER TABLE liste_torneo ADD CONSTRAINT liste_torneo_torneo_id_fkey "
                        "FOREIGN KEY (torneo_id) REFERENCES tornei(id) ON DELETE SET NULL"
                    ))
                    conn.commit()
                    print("Migration: Re-created liste_torneo.torneo_id FK")
            except Exception as e:
                print(f"Migration warning (liste_torneo.torneo_id FK): {e}")
                conn.rollback()

            # ---- tornei_categorie: un torneo iscrive N categorie, ognuna col suo foglio ----
            # Nasce perche' il torneo aveva UNA categoria addosso: iscrivere Pulcini 2016 ed
            # Esordienti 2015 alla stessa Winter Cup significava creare due tornei omonimi, con due
            # calendari separati e due fogli da consegnare dove l'organizzatore ne aspetta uno per
            # torneo. Da qui la suddivisione per categorie del calendario, come il weekend.
            try:
                conn.execute(text("""
                    CREATE TABLE IF NOT EXISTS tornei_categorie (
                        id SERIAL PRIMARY KEY,
                        torneo_id INTEGER NOT NULL REFERENCES tornei(id) ON DELETE CASCADE,
                        categoria_id INTEGER NOT NULL REFERENCES categorie(id),
                        CONSTRAINT uq_tornei_categorie UNIQUE (torneo_id, categoria_id)
                    )
                """))
                conn.execute(text("CREATE INDEX IF NOT EXISTS ix_tornei_categorie_categoria "
                                  "ON tornei_categorie(categoria_id)"))
                # Retrodata: i tornei nati ieri avevano la categoria addosso, e quell'unica
                # categoria E' l'iscrizione vera. Senza questo i due tornei gia' creati sarebbero
                # rimasti senza categorie iscritte, e il calendario sarebbe apparso vuoto.
                conn.execute(text("""
                    INSERT INTO tornei_categorie (torneo_id, categoria_id)
                    SELECT t.id, t.categoria_id
                    FROM tornei t
                    WHERE t.categoria_id IS NOT NULL
                      AND NOT EXISTS (
                          SELECT 1 FROM tornei_categorie tc
                          WHERE tc.torneo_id = t.id AND tc.categoria_id = t.categoria_id
                      )
                """))
                conn.commit()
                print("Migration: Created tornei_categorie")
            except Exception as e:
                print(f"Migration warning (tornei_categorie): {e}")
                conn.rollback()

            # ---- la categoria sulla singola gara, come partite.categoria_id sul weekend ----
            try:
                conn.execute(text(
                    "ALTER TABLE tornei_gare ADD COLUMN IF NOT EXISTS categoria_id INTEGER "
                    "REFERENCES categorie(id)"
                ))
                # Stesso buco gia' visto su liste_torneo.torneo_id: "ADD COLUMN IF NOT EXISTS" e'
                # un no-op quando la colonna esiste, e in quel caso la REFERENCES inline non viene
                # mai eseguita, quindi la FK non c'e' e nessuno lo dice. ADD CONSTRAINT non ha una
                # forma IF NOT EXISTS, allora prima si guarda pg_constraint.
                manca = conn.execute(text("""
                    SELECT count(*) FROM pg_constraint c
                    JOIN pg_class ct ON ct.oid = c.conrelid
                    JOIN pg_class cf ON cf.oid = c.confrelid
                    WHERE c.contype = 'f'
                      AND ct.relname = 'tornei_gare'
                      AND cf.relname = 'categorie'
                """)).scalar()
                if not manca:
                    conn.execute(text(
                        "ALTER TABLE tornei_gare ADD CONSTRAINT tornei_gare_categoria_id_fkey "
                        "FOREIGN KEY (categoria_id) REFERENCES categorie(id)"
                    ))
                    print("Migration: Re-created tornei_gare.categoria_id FK")
                # Retrodata: le gare di un torneo che ha una sola categoria iscritta appartengono
                # a quella. Non si legge tornei.categoria_id, che puo' essere NULL o la "prima" di
                # molte: qui serve l'unica iscrizione, se e una sola.
                conn.execute(text("""
                    UPDATE tornei_gare g SET categoria_id = tc.categoria_id
                    FROM tornei_categorie tc
                    WHERE g.torneo_id = tc.torneo_id
                      AND g.categoria_id IS NULL
                      AND (SELECT count(*) FROM tornei_categorie t2
                           WHERE t2.torneo_id = g.torneo_id) = 1
                """))
                conn.commit()
                print("Migration: Added tornei_gare.categoria_id")
            except Exception as e:
                print(f"Migration warning (tornei_gare.categoria_id): {e}")
                conn.rollback()

            # ---- il foglio da consegnare diventa uno per categoria ----
            # ux_liste_torneo_torneo diceva "un torneo produce una sola lista". Con le categorie
            # iscritte a piu' d'una quel vincolo e' sbagliato, non solo stretto: l'organizzatore
            # riceve UN foglio giocatori PER CATEGORIA, quindi due categorie sono due liste legittime
            # dello stesso torneo e l'UNIQUE vecchio ne avrebbe rifiutata una. L'UNIQUE parziale
            # nuovo resta altrettanto severo, solo sull'asse giusto: due fogli per la stessa
            # categoria dello stesso torneo restano impossibili.
            try:
                conn.execute(text("DROP INDEX IF EXISTS ux_liste_torneo_torneo"))
                conn.execute(text(
                    "CREATE UNIQUE INDEX IF NOT EXISTS ux_liste_torneo_torneo_categoria "
                    "ON liste_torneo(torneo_id, categoria_id) WHERE torneo_id IS NOT NULL"
                ))
                conn.commit()
                print("Migration: Lista Tornei unica per (torneo, categoria)")
            except Exception as e:
                print(f"Migration warning (ux_liste_torneo_torneo_categoria): {e}")
                conn.rollback()

            # ---- il mister del torneo ----
            # Il torneo ha UN referente, non uno per categoria: l'organizzatore chiama una persona
            # sola la mattina della domenica, e con le gare su due categorie il mister della singola
            # partita non dice chi risponde del torneo intero. Nessuna FK su mister_id, come su
            # partite.mister_id: l'utente puo' essere cancellato e un vincolo qui trasformerebbe
            # quella cancellazione in un errore o in un torneo perso per cascata
            try:
                conn.execute(text("ALTER TABLE tornei ADD COLUMN IF NOT EXISTS mister_id INTEGER"))
                conn.execute(text("ALTER TABLE tornei ADD COLUMN IF NOT EXISTS mister_manuale VARCHAR(100)"))
                conn.commit()
                print("Migration: Added mister_id, mister_manuale to tornei")
            except Exception as e:
                print(f"Migration warning (tornei mister): {e}")
                conn.rollback()

            # ---- le squadre INTERNE di un torneo ----
            # Il torneo interno del giorno (generato dalle presenze in Registro) schiera piu' squadre
            # della societa' che si sfidano fra loro: le "squadre" dei tornei esterni sono le
            # categorie iscritte (tornei_categorie) e non bastano piu'. Le gare restano in
            # tornei_gare con avversario = "Squadra A vs Squadra B": per convocazioni, PDF e
            # ProgrammazionePartite una gara interna e' una gara come le altre, e duplicare il
            # calendario vorrebbe dire due motori che il giorno dopo non si assomigliano piu'.
            try:
                conn.execute(text("""
                    CREATE TABLE IF NOT EXISTS tornei_squadre (
                        id SERIAL PRIMARY KEY,
                        torneo_id INTEGER NOT NULL REFERENCES tornei(id) ON DELETE CASCADE,
                        nome VARCHAR(120) NOT NULL,
                        ordine INTEGER DEFAULT 0,
                        CONSTRAINT uq_tornei_squadre_nome UNIQUE (torneo_id, nome)
                    )
                """))
                conn.execute(text("CREATE INDEX IF NOT EXISTS ix_tornei_squadre_torneo ON tornei_squadre(torneo_id)"))
                conn.commit()
                print("Migration: Created tornei_squadre")
            except Exception as e:
                print(f"Migration warning (tornei_squadre): {e}")
                conn.rollback()

            try:
                conn.execute(text("""
                    CREATE TABLE IF NOT EXISTS tornei_squadre_giocatori (
                        id SERIAL PRIMARY KEY,
                        squadra_id INTEGER NOT NULL REFERENCES tornei_squadre(id) ON DELETE CASCADE,
                        persona_id INTEGER NOT NULL REFERENCES persone(id),
                        riserva INTEGER NOT NULL DEFAULT 0,
                        CONSTRAINT uq_tornei_squadre_giocatori UNIQUE (squadra_id, persona_id)
                    )
                """))
                conn.execute(text(
                    "CREATE INDEX IF NOT EXISTS ix_tornei_squadre_giocatori_squadra "
                    "ON tornei_squadre_giocatori(squadra_id)"))
                conn.commit()
                print("Migration: Created tornei_squadre_giocatori")
            except Exception as e:
                print(f"Migration warning (tornei_squadre_giocatori): {e}")
                conn.rollback()

            # ---- la convocazione di una gara di TORNEO ----
            # "Convocazioni Tornei" deve permettere la convocazione stile Convocazioni per ogni gara
            # del calendario. Non nasce una tabella nuova: il meccanismo dei convocati (la griglia a
            # slot, convocazione_giocatori con posizione e non_presente, il foglio PDF) vive gia' qui,
            # e duplicarlo vorrebbe dire due motori che il giorno dopo non si assomigliano piu' — la
            # stessa ragione per cui i due calendari PDF sono passati da pdfTHOF.js.
            #
            # Il discriminatore sta su `convocazioni` e non su `convocazione_gare` perche' il foglio di
            # un torneo e' UN foglio per UNA gara: il foglio coincide con la gara. Mettendolo sul
            # figlio, cancellando la gara restava il foglio padre senza nessuna gara dentro (l'analogo
            # del "foglio orfano" che per liste_torneo e' stato gestito esplicitamente). Con la FK qui
            # e ON DELETE CASCADE, cancellare la gara di torneo si porta dietro la sua convocazione.
            #
            # weekend_id resta NULL e tornei_gara_id viene valorizzato: NON si finge un weekend. Le
            # righe con weekend_id NULL sono gia' 4 su 14 in produzione, quindi "non avere un weekend"
            # non e' di per se' uno stato illegale, e la migrazione non deve rompere le righe vecchie.
            try:
                conn.execute(text(
                    "ALTER TABLE convocazioni ADD COLUMN IF NOT EXISTS tornei_gara_id INTEGER "
                    "REFERENCES tornei_gare(id) ON DELETE CASCADE"))
                conn.execute(text(
                    "CREATE INDEX IF NOT EXISTS ix_convocazioni_tornei_gara_id "
                    "ON convocazioni(tornei_gara_id) WHERE tornei_gara_id IS NOT NULL"))
                conn.commit()
                print("Migration: Added tornei_gara_id to convocazioni")
            except Exception as e:
                print(f"Migration warning (convocazioni.tornei_gara_id): {e}")
                conn.rollback()

            # Il vincolo che conta: un foglio o e' del weekend o e' di una gara di torneo, non tutti e
            # due. Senza, lo stesso foglio potrebbe essere letto da entrambe le pagine con dati
            # incoerenti, e `partita_id` — che su convocazione_gare non ha nessuna FK, quindi il DB non
            # dice niente — resterebbe libero di puntare a una partita di campionato mentre il foglio e'
            # di torneo. E' la classe di difetti "plausibile e falso": nessun errore da nessuna parte.
            #
            # NON e' un XOR: le righe esistenti con entrambi NULL (4 su 14 su PROD, nate da weekend
            # cancellati o da codice vecchio) devono restare valide, perche' una migrazione che fallisce
            # su produzione perche' i dati reali non tornano non e' un vincolo, e' un deploy rotto.
            # Si vieta solo il "tutti e due", che e' l'unico caso davvero illegale. ADD CONSTRAINT non
            # ha IF NOT EXISTS: si controlla pg_constraint, come per liste_torneo_torneo_id_fkey.
            try:
                ha_check = conn.execute(text(
                    "SELECT 1 FROM pg_constraint WHERE conname = 'ck_convocazioni_uno_dei_due'")).fetchone()
                if not ha_check:
                    conn.execute(text(
                        "ALTER TABLE convocazioni ADD CONSTRAINT ck_convocazioni_uno_dei_due "
                        "CHECK (NOT (weekend_id IS NOT NULL AND tornei_gara_id IS NOT NULL))"))
                    conn.commit()
                    print("Migration: Check ck_convocazioni_uno_dei_due")
            except Exception as e:
                print(f"Migration warning (ck_convocazioni_uno_dei_due): {e}")
                conn.rollback()

            # ---- convocazione_gare.tornei_gara_id: le gare di torneo DENTRO il foglio del weekend ----
            # Dal 15/12/2026 il titolare ha chiesto che le gare di torneo cadute in un weekend stiano
            # DENTRO il foglio del weekend, non in fogli separati: il mister compila UN foglio per
            # weekend, con le gare di campionato E quelle di torneo. La riga della gara di torneo e'
            # un figlio con la FK qui, ON DELETE CASCADE: cancellando la gara dal calendario del
            # torneo sparisce la riga dal foglio, non il foglio intero — quello resta del weekend con
            # le sue altre gare. Il CHECK sul padre (uno_dei_due) non cambia: il foglio del weekend ha
            # weekend_id e basta, e le righe con partita_id e tornei_gara_id insieme sono un errore del
            # client che qui non si verifica (il router non scrive mai i due insieme).
            try:
                conn.execute(text(
                    "ALTER TABLE convocazione_gare ADD COLUMN IF NOT EXISTS tornei_gara_id INTEGER "
                    "REFERENCES tornei_gare(id) ON DELETE CASCADE"))
                conn.execute(text(
                    "CREATE INDEX IF NOT EXISTS ix_convocazione_gare_tornei_gara_id "
                    "ON convocazione_gare(tornei_gara_id) WHERE tornei_gara_id IS NOT NULL"))
                conn.commit()
                print("Migration: Added tornei_gara_id to convocazione_gare")
            except Exception as e:
                print(f"Migration warning (convocazione_gare.tornei_gara_id): {e}")
                conn.rollback()

            # ---- tornei.categoria_id: rendere VERO cio' che il modello dichiara dal 2026-11-20 ----
            # `models/partite.py::Torneo.categoria_id` dice `nullable=True` e il commento accanto dice
            # "Nullable dal 2026-11-20", ma la migrazione corrispondente non era mai stata scritta: misurato
            # il 2026-11-25 `information_schema.columns.is_nullable` da' **NO su DEV e NO su PROD**. Un
            # modello che promette una cosa e uno schema che ne applica un'altra e' il modo in cui un
            # `db.commit()` prende IntegrityError in produzione senza che nessun test lo veda, perche' i test
            # passano dall'API e l'API scrive sempre `categorie_ids[0]` — il NULL non lo manda nessuno.
            # E' la stessa classe di "plausibile e falso" di `persone.codice_fiscale`, che il modello dice
            # String(16) e la colonna e' varchar(255).
            #
            # DROP NOT NULL non ha IF NOT EXISTS (ne' esiste IF NULL): si interroga information_schema, come
            # si fa per pg_constraint qui sopra. Idempotente per costruzione: a colonna gia' nullable il
            # blocco non esegue nulla **e non stampa nessun warning**, perche' il rumore nei log di
            # migrazione e' il posto dove un guasto vero si nasconde (nota create_all).
            #
            # NON tocca i dati: nessuna riga viene riscritta. Misurato il 2026-11-25 su PROD, 10 tornei su
            # 10 hanno gia' la loro prima categoria scritta; e `POST /tornei/` continua a rifiutare un
            # torneo senza categorie con 400 in `_valida`, quindi dall'app un torneo senza categoria non
            # nasce nemmeno adesso. Questa migrazione non apre una strada nuova: chiude la promessa del
            # modello, cosi' chi scrive codice legge una cosa sola.
            try:
                nullable = conn.execute(text(
                    "SELECT is_nullable FROM information_schema.columns "
                    "WHERE table_schema = current_schema() AND table_name = 'tornei' "
                    "  AND column_name = 'categoria_id'"
                )).scalar()
                if nullable == "NO":
                    conn.execute(text("ALTER TABLE tornei ALTER COLUMN categoria_id DROP NOT NULL"))
                    conn.commit()
                    print("Migration: tornei.categoria_id ora nullable (il modello lo dichiarava dal 2026-11-20)")
            except Exception as e:
                print(f"Migration warning (tornei.categoria_id nullable): {e}")
                conn.rollback()

            # `persone.data_uscita`: il giorno dal quale un ragazzo non fa piu' parte della societa'
            # (trasferimento ad altra societa', rinuncia, fine attivita').
            #
            # Perche' una colonna e non un booleano, e perche' non si cancella la riga: la domanda
            # del titolare del 2026-12-02 era «come posso toglierla dalle liste SENZA pero' perdere
            # il suo storico?». L'unica azione che l'interfaccia offriva era `DELETE /persone/{id}`,
            # che prima di cancellare la persona si porta via `registro`, `valutazioni`,
            # `infortuni`, `schede_allenamento`, `liste_torneo_giocatori`, `convocazione_giocatori`
            # e `openday`. Lo storico e' agganciato a `persona_id`, quindi la riga di anagrafica
            # deve restare: e' la data che la toglie dalle liste.
            #
            # `create_all` non aggiunge colonne a una tabella che esiste gia' (nota `create_all`
            # piu' su, e `persone.codice_fiscale` varchar(255) contro il modello String(16)),
            # quindi su DEV e PROD questa colonna nasce SOLO qui.
            #
            # Nessun indice: `persone` su PROD e' 127 righe e il filtro lavora gia' dentro una
            # query che filtra per `categoria_id` o `societa_id`. Un indice su una colonna cosi'
            # poco selettiva, su una tabella cosi' piccola, sarebbe solo una riga in piu' da
            # spiegare.
            try:
                esiste = conn.execute(text(
                    "SELECT 1 FROM information_schema.columns "
                    "WHERE table_schema = current_schema() AND table_name = 'persone' "
                    "  AND column_name = 'data_uscita'"
                )).first()
                if not esiste:
                    conn.execute(text("ALTER TABLE persone ADD COLUMN data_uscita DATE"))
                    conn.commit()
                    print("Migration: persone.data_uscita aggiunta (il giorno dell'uscita, non un flag da cancellare)")
            except Exception as e:
                print(f"Migration warning (persone.data_uscita): {e}")
                conn.rollback()

            # Le squadre di un torneo interno collegate alle gare + il risultato. Le gare dei
            # tornei normali le lasciano NULL: li' l'avversario e' una squadra esterna che esiste
            # solo nella stringa. Il backfill qui sotto aggancia retroattivamente le gare degli
            # interni creati prima che le colonne esistessero: l'avversario di quelle gare e'
            # "Squadra A vs Squadra B" con i nomi ESATTI delle squadre (li ha scritti il POST
            # /interno dallo stesso elenco), quindi split_part e' un match sicuro. Idempotente:
            # tocca solo le righe ancora senza squadra_casa_id, cosi' se un nome squadra cambia
            # dopo il backfill la gara non viene riagganciata a un nome vecchio.
            try:
                for col, ddl in [("squadra_casa_id", "INTEGER REFERENCES tornei_squadre(id)"),
                                 ("squadra_ospite_id", "INTEGER REFERENCES tornei_squadre(id)"),
                                 ("gol_casa", "INTEGER"),
                                 ("gol_ospite", "INTEGER")]:
                    esiste = conn.execute(text(
                        "SELECT 1 FROM information_schema.columns "
                        "WHERE table_schema = current_schema() AND table_name = 'tornei_gare' "
                        "  AND column_name = :c"
                    ), {"c": col}).first()
                    if not esiste:
                        conn.execute(text(f"ALTER TABLE tornei_gare ADD COLUMN {col} {ddl}"))
                        conn.commit()
                        print(f"Migration: tornei_gare.{col} aggiunta")
                agganciate = conn.execute(text("""
                    UPDATE tornei_gare g
                    SET squadra_casa_id = s.id
                    FROM tornei_squadre s
                    WHERE g.torneo_id = s.torneo_id
                      AND g.squadra_casa_id IS NULL
                      AND split_part(g.avversario, ' vs ', 1) = s.nome
                """))
                conn.execute(text("""
                    UPDATE tornei_gare g
                    SET squadra_ospite_id = s.id
                    FROM tornei_squadre s
                    WHERE g.torneo_id = s.torneo_id
                      AND g.squadra_ospite_id IS NULL
                      AND split_part(g.avversario, ' vs ', 2) = s.nome
                """))
                conn.commit()
                if agganciate.rowcount:
                    print(f"Migration: backfill squadre interne su {agganciate.rowcount} gare")
            except Exception as e:
                print(f"Migration warning (tornei_gare squadre interne): {e}")
                conn.rollback()

            # Sicurezza Pacchetto 2 (M-01): colonne per revoca server-side dei JWT e stato account
            try:
                for col, ddl in [
                    ("token_version", "INTEGER NOT NULL DEFAULT 1"),
                    ("is_active", "BOOLEAN NOT NULL DEFAULT TRUE"),
                ]:
                    esiste = conn.execute(text(
                        "SELECT 1 FROM information_schema.columns "
                        "WHERE table_schema = current_schema() AND table_name = 'utenti' "
                        "  AND column_name = :c"
                    ), {"c": col}).first()
                    if not esiste:
                        conn.execute(text(f"ALTER TABLE utenti ADD COLUMN {col} {ddl}"))
                        conn.commit()
                        print(f"Migration: utenti.{col} aggiunta")
            except Exception as e:
                print(f"Migration warning (utenti token_version/is_active): {e}")
                conn.rollback()

            # Sicurezza Pacchetto 2 (H-03): allarga openday.tel_papa/tel_mamma da VARCHAR(20)
            # a VARCHAR(255) per contenere i ciphertext AES-256-GCM dei numeri di telefono
            try:
                for col in ("tel_papa", "tel_mamma"):
                    row = conn.execute(text(
                        "SELECT character_maximum_length FROM information_schema.columns "
                        "WHERE table_schema = current_schema() AND table_name = 'openday' "
                        "  AND column_name = :c"
                    ), {"c": col}).first()
                    if row and row[0] is not None and row[0] < 255:
                        conn.execute(text(f"ALTER TABLE openday ALTER COLUMN {col} TYPE VARCHAR(255)"))
                        conn.commit()
                        print(f"Migration: openday.{col} allargata a VARCHAR(255)")
            except Exception as e:
                print(f"Migration warning (openday tel VARCHAR(255)): {e}")
                conn.rollback()

        finally:
            if has_lock:
                try:
                    conn.execute(text("SELECT pg_advisory_unlock(84729103)"))
                    conn.commit()
                except Exception:
                    pass
            conn.close()
