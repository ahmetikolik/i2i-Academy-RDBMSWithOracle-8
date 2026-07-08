package com.oraclet.sql;

import org.springframework.stereotype.Repository;

import javax.sql.DataSource;
import java.sql.*;
import java.util.ArrayList;
import java.util.List;

@Repository
public class BookRepository {

    private final DataSource dataSource;

    public BookRepository(DataSource dataSource) {
        this.dataSource = dataSource;
    }

    /**
     * Ham delimited string'i PL/SQL fonksiyonlariyla XML ve JSON'a cevirir,
     * ardindan INSERT_DATA prosedurune gonderir.
     *
     * Format: title|author|publisher;title2|author2|publisher2
     */
    public void importBooks(String rawData) throws SQLException {
        try (Connection conn = dataSource.getConnection()) {

            // 1. PL/SQL fonksiyonunu cagirarak XML olustur
            String xml;
            try (CallableStatement cs = conn.prepareCall("{ ? = call BOOK_OPERATIONS.PARSE_TO_XML(?) }")) {
                cs.registerOutParameter(1, Types.CLOB);
                cs.setString(2, rawData);
                cs.execute();
                xml = cs.getString(1);
            }

            // 2. PL/SQL fonksiyonunu cagirarak JSON olustur
            String json;
            try (CallableStatement cs = conn.prepareCall("{ ? = call BOOK_OPERATIONS.PARSE_TO_JSON(?) }")) {
                cs.registerOutParameter(1, Types.CLOB);
                cs.setString(2, rawData);
                cs.execute();
                json = cs.getString(1);
            }

            // 3. Olusturulan XML ve JSON verilerini INSERT prosedurune gonder
            try (CallableStatement cs = conn.prepareCall("{ call BOOK_OPERATIONS.INSERT_DATA(?, ?) }")) {
                cs.setString(1, xml);
                cs.setString(2, json);
                cs.execute();
            }
        }
    }

    /**
     * PL/SQL cursor prosedurunu cagirarak tum kitaplari getirir.
     * SYS_REFCURSOR ile donen ResultSet'i BookDTO listesine cevirir.
     */
    public List<BookDTO> getAllBooks() throws SQLException {
        List<BookDTO> books = new ArrayList<>();

        // OracleTypes.CURSOR = -10
        try (Connection conn = dataSource.getConnection();
             CallableStatement cs = conn.prepareCall("{ call BOOK_OPERATIONS.GET_ALL_BOOKS(?) }")) {

            cs.registerOutParameter(1, -10);
            cs.execute();

            try (ResultSet rs = (ResultSet) cs.getObject(1)) {
                while (rs.next()) {
                    BookDTO book = new BookDTO();
                    book.setId(rs.getLong("id"));
                    book.setTitle(rs.getString("title"));
                    book.setAuthorName(rs.getString("author_name"));
                    book.setPublisherName(rs.getString("publisher_name"));
                    books.add(book);
                }
            }
        }
        return books;
    }
}
