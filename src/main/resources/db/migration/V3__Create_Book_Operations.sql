-- =============================================
-- BOOK_OPERATIONS PL/SQL Package
-- =============================================
-- Tum veritabani islemlerini kapsulleyen paket.
-- Fonksiyonlar: PARSE_TO_XML, PARSE_TO_JSON
-- Prosedurler: INSERT_DATA, GET_ALL_BOOKS
-- =============================================

-- Paket Tanimi (Specification)
CREATE OR REPLACE PACKAGE BOOK_OPERATIONS AS
    FUNCTION PARSE_TO_XML(p_raw_data IN VARCHAR2) RETURN CLOB;
    FUNCTION PARSE_TO_JSON(p_raw_data IN VARCHAR2) RETURN CLOB;
    PROCEDURE INSERT_DATA(p_xml IN CLOB, p_json IN CLOB);
    PROCEDURE GET_ALL_BOOKS(p_cursor OUT SYS_REFCURSOR);
END BOOK_OPERATIONS;
/

-- Paket Govdesi (Body)
CREATE OR REPLACE PACKAGE BODY BOOK_OPERATIONS AS

    -- =============================================
    -- XML Parsing Fonksiyonu
    -- Ham delimited string'i parse ederek XML formatina cevirir.
    -- Giris formati: title|author|publisher;title2|author2|publisher2
    -- =============================================
    FUNCTION PARSE_TO_XML(p_raw_data IN VARCHAR2) RETURN CLOB IS
        v_xml       CLOB;
        v_record    VARCHAR2(4000);
        v_remaining VARCHAR2(32767);
        v_sep_pos   NUMBER;
        v_pos1      NUMBER;
        v_pos2      NUMBER;
        v_title     VARCHAR2(255);
        v_author    VARCHAR2(255);
        v_publisher VARCHAR2(255);
    BEGIN
        -- Bos veri kontrolu
        IF p_raw_data IS NULL OR LENGTH(TRIM(p_raw_data)) = 0 THEN
            RAISE_APPLICATION_ERROR(-20001, 'Raw data bos olamaz!');
        END IF;

        v_xml := '<books>';
        v_remaining := TRIM(p_raw_data);

        WHILE v_remaining IS NOT NULL LOOP
            -- Kayitlari ';' ile ayir
            v_sep_pos := INSTR(v_remaining, ';');
            IF v_sep_pos > 0 THEN
                v_record    := SUBSTR(v_remaining, 1, v_sep_pos - 1);
                v_remaining := SUBSTR(v_remaining, v_sep_pos + 1);
                -- Kalan kisim sadece bosluksa donguden cik
                IF LENGTH(TRIM(v_remaining)) = 0 THEN
                    v_remaining := NULL;
                END IF;
            ELSE
                v_record    := v_remaining;
                v_remaining := NULL;
            END IF;

            -- Alanlari '|' ile ayir
            v_pos1 := INSTR(v_record, '|', 1, 1);
            v_pos2 := INSTR(v_record, '|', 1, 2);

            IF v_pos1 = 0 OR v_pos2 = 0 THEN
                RAISE_APPLICATION_ERROR(-20003,
                    'Her kayit title|author|publisher formatinda olmali. Hatali kayit: ' || v_record);
            END IF;

            v_title     := TRIM(SUBSTR(v_record, 1, v_pos1 - 1));
            v_author    := TRIM(SUBSTR(v_record, v_pos1 + 1, v_pos2 - v_pos1 - 1));
            v_publisher := TRIM(SUBSTR(v_record, v_pos2 + 1));

            -- XML elemani olustur
            v_xml := v_xml ||
                     '<book>' ||
                       '<title>'     || v_title     || '</title>' ||
                       '<author>'    || v_author    || '</author>' ||
                       '<publisher>' || v_publisher || '</publisher>' ||
                     '</book>';
        END LOOP;

        v_xml := v_xml || '</books>';
        RETURN v_xml;
    END PARSE_TO_XML;

    -- =============================================
    -- JSON Parsing Fonksiyonu
    -- Ham delimited string'i parse ederek JSON formatina cevirir.
    -- =============================================
    FUNCTION PARSE_TO_JSON(p_raw_data IN VARCHAR2) RETURN CLOB IS
        v_json      CLOB;
        v_record    VARCHAR2(4000);
        v_remaining VARCHAR2(32767);
        v_sep_pos   NUMBER;
        v_pos1      NUMBER;
        v_pos2      NUMBER;
        v_title     VARCHAR2(255);
        v_author    VARCHAR2(255);
        v_publisher VARCHAR2(255);
        v_first     BOOLEAN := TRUE;
    BEGIN
        -- Bos veri kontrolu
        IF p_raw_data IS NULL OR LENGTH(TRIM(p_raw_data)) = 0 THEN
            RAISE_APPLICATION_ERROR(-20001, 'Raw data bos olamaz!');
        END IF;

        v_json := '{"books":[';
        v_remaining := TRIM(p_raw_data);

        WHILE v_remaining IS NOT NULL LOOP
            -- Kayitlari ';' ile ayir
            v_sep_pos := INSTR(v_remaining, ';');
            IF v_sep_pos > 0 THEN
                v_record    := SUBSTR(v_remaining, 1, v_sep_pos - 1);
                v_remaining := SUBSTR(v_remaining, v_sep_pos + 1);
                IF LENGTH(TRIM(v_remaining)) = 0 THEN
                    v_remaining := NULL;
                END IF;
            ELSE
                v_record    := v_remaining;
                v_remaining := NULL;
            END IF;

            -- Alanlari '|' ile ayir
            v_pos1 := INSTR(v_record, '|', 1, 1);
            v_pos2 := INSTR(v_record, '|', 1, 2);

            IF v_pos1 = 0 OR v_pos2 = 0 THEN
                RAISE_APPLICATION_ERROR(-20003,
                    'Her kayit title|author|publisher formatinda olmali. Hatali kayit: ' || v_record);
            END IF;

            v_title     := TRIM(SUBSTR(v_record, 1, v_pos1 - 1));
            v_author    := TRIM(SUBSTR(v_record, v_pos1 + 1, v_pos2 - v_pos1 - 1));
            v_publisher := TRIM(SUBSTR(v_record, v_pos2 + 1));

            -- JSON elemani olustur
            IF NOT v_first THEN
                v_json := v_json || ',';
            END IF;
            v_first := FALSE;

            -- Cifte tirnak karakterlerini escape et
            v_json := v_json ||
                      '{"title":"'     || REPLACE(v_title, '"', '\"')     || '",' ||
                       '"author":"'    || REPLACE(v_author, '"', '\"')    || '",' ||
                       '"publisher":"' || REPLACE(v_publisher, '"', '\"') || '"}';
        END LOOP;

        v_json := v_json || ']}';
        RETURN v_json;
    END PARSE_TO_JSON;

    -- =============================================
    -- Veri Ekleme Proseduru
    -- XML ve JSON string'lerini Oracle XMLTABLE ve JSON_TABLE ile parse eder.
    -- Normalize tablolara (AUTHORS, PUBLISHERS, BOOKS) foreign key butunlugunu
    -- koruyarak INSERT yapar.
    -- =============================================
    PROCEDURE INSERT_DATA(p_xml IN CLOB, p_json IN CLOB) IS
        v_author_id    NUMBER;
        v_publisher_id NUMBER;
        v_xml_count    NUMBER := 0;
        v_json_count   NUMBER := 0;
    BEGIN
        -- Girdi dogrulamasi
        IF p_xml IS NULL OR p_json IS NULL THEN
            RAISE_APPLICATION_ERROR(-20001, 'XML veya JSON verisi bos olamaz!');
        END IF;

        -- JSON_TABLE ile JSON kayit sayisini kontrol et
        SELECT COUNT(*) INTO v_json_count
        FROM JSON_TABLE(p_json, '$.books[*]'
            COLUMNS (
                title VARCHAR2(255) PATH '$.title'
            )
        );

        -- XMLTABLE ile XML kayit sayisini kontrol et
        SELECT COUNT(*) INTO v_xml_count
        FROM XMLTABLE('/books/book'
            PASSING XMLTYPE(p_xml)
            COLUMNS
                title VARCHAR2(255) PATH 'title'
        );

        -- XML ve JSON kayit sayilarinin uyumunu dogrula
        IF v_xml_count != v_json_count THEN
            RAISE_APPLICATION_ERROR(-20005,
                'XML ve JSON kayit sayilari uyusmuyor! XML: ' || v_xml_count || ', JSON: ' || v_json_count);
        END IF;

        IF v_xml_count = 0 THEN
            RAISE_APPLICATION_ERROR(-20006, 'Hicbir kayit bulunamadi!');
        END IF;

        -- XMLTABLE ile XML'den veri cikartarak normalize tablolara INSERT yap
        FOR rec IN (
            SELECT title, author, publisher
            FROM XMLTABLE('/books/book'
                PASSING XMLTYPE(p_xml)
                COLUMNS
                    title     VARCHAR2(255) PATH 'title',
                    author    VARCHAR2(255) PATH 'author',
                    publisher VARCHAR2(255) PATH 'publisher'
            )
        ) LOOP
            -- Her alan dolu olmali
            IF rec.title IS NULL OR rec.author IS NULL OR rec.publisher IS NULL THEN
                RAISE_APPLICATION_ERROR(-20004,
                    'Kitap bilgileri eksik: title, author ve publisher alanlari zorunludur.');
            END IF;

            -- Yazari ekle veya mevcut id'sini getir
            BEGIN
                SELECT id INTO v_author_id FROM AUTHORS WHERE name = rec.author;
            EXCEPTION
                WHEN NO_DATA_FOUND THEN
                    INSERT INTO AUTHORS (name) VALUES (rec.author)
                    RETURNING id INTO v_author_id;
            END;

            -- Yayineviyi ekle veya mevcut id'sini getir
            BEGIN
                SELECT id INTO v_publisher_id FROM PUBLISHERS WHERE name = rec.publisher;
            EXCEPTION
                WHEN NO_DATA_FOUND THEN
                    INSERT INTO PUBLISHERS (name) VALUES (rec.publisher)
                    RETURNING id INTO v_publisher_id;
            END;

            -- Kitabi ekle (foreign key iliskilerini koru)
            INSERT INTO BOOKS (title, author_id, publisher_id)
            VALUES (rec.title, v_author_id, v_publisher_id);
        END LOOP;

        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
            -- Kendi hata kodlarimizi (ORA-20xxx) oldugu gibi ilet
            IF SQLCODE BETWEEN -20999 AND -20000 THEN
                RAISE;
            ELSE
                RAISE_APPLICATION_ERROR(-20002,
                    'Veri eklenirken hata olustu: ' || SQLERRM);
            END IF;
    END INSERT_DATA;

    -- =============================================
    -- Veri Getirme Proseduru
    -- Explicit Cursor kullanarak tum kitap kayitlarini
    -- JOIN ile birlestirilmis sekilde cagrici tarafa dondurur.
    -- =============================================
    PROCEDURE GET_ALL_BOOKS(p_cursor OUT SYS_REFCURSOR) IS
    BEGIN
        OPEN p_cursor FOR
            SELECT b.id,
                   b.title,
                   a.name AS author_name,
                   p.name AS publisher_name
            FROM BOOKS b
            LEFT JOIN AUTHORS a    ON b.author_id    = a.id
            LEFT JOIN PUBLISHERS p ON b.publisher_id = p.id
            ORDER BY b.id;
    END GET_ALL_BOOKS;

END BOOK_OPERATIONS;
/