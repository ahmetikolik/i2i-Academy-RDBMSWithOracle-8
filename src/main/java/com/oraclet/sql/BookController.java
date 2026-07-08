package com.oraclet.sql;

import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.sql.SQLException;
import java.util.List;

@RestController
@RequestMapping("/api/books")
public class BookController {

    private final BookRepository bookRepository;

    public BookController(BookRepository bookRepository) {
        this.bookRepository = bookRepository;
    }

    /**
     * GET /api/books
     * PL/SQL cursor prosedurunu cagirarak tum kitap detaylarini JSON dizisi olarak dondurur.
     */
    @GetMapping
    public ResponseEntity<List<BookDTO>> getAllBooks() {
        try {
            List<BookDTO> books = bookRepository.getAllBooks();
            return ResponseEntity.ok(books);
        } catch (SQLException e) {
            return ResponseEntity.status(500).build();
        }
    }

    /**
     * POST /api/books/import
     * Ham delimited string alir, PL/SQL fonksiyonlariyla XML ve JSON'a donusturur,
     * ardindan INSERT prosedurune gonderir.
     * PL/SQL RAISE_APPLICATION_ERROR hatalari HTTP 400 olarak donulur.
     */
    @PostMapping("/import")
    public ResponseEntity<String> importBooks(@RequestBody String rawData) {
        try {
            bookRepository.importBooks(rawData);
            return ResponseEntity.ok("Veriler basariyla eklendi.");
        } catch (SQLException e) {
            int errorCode = e.getErrorCode();
            // ORA-20000 ile ORA-20999 arasi: RAISE_APPLICATION_ERROR hatalari
            if (errorCode >= 20000 && errorCode <= 20999) {
                return ResponseEntity.badRequest()
                        .body("Validasyon hatasi: " + e.getMessage());
            }
            return ResponseEntity.status(500)
                    .body("Veritabani hatasi: " + e.getMessage());
        }
    }
}
