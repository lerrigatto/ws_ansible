/*
 * rastertosp201n - CUPS raster filter for the Ricoh SP 201N DDST (macOS/Linux)
 *
 * Usage (by CUPS): rastertosp201n job-id user title copies options [file]
 *
 * Output is PJL wrapping one JBIG1 bitmap per page. The protocol and JBIG
 * parameters come from the ricoh-sp100 project's pstoricohddst-gdi script;
 * structure is based on ignito-pg/ricoh-sp201-cups (MIT).
 * Links against jbigkit, so distributed binaries fall under the GPL v2+.
 */
#include <cups/cups.h>
#include <cups/raster.h>
#include <fcntl.h>
#include <jbig.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <time.h>
#include <unistd.h>

#define UEL "\033%-12345X"
#define POINTS_PER_INCH 72.0
#define MAX_PAGE_PIXELS 20000u
#define MAX_USER_LEN 32
#define INITIAL_BUFFER 65536

/* Equivalent to "pbmtojbg -q -p 72 -o 3 -m 0", which this printer requires. */
#define JBIG_ORDER (JBG_ILEAVE | JBG_SMID)
#define JBIG_OPTIONS (JBG_LRLTWO | JBG_TPBON)

typedef struct {
    unsigned char *data;
    size_t size, capacity;
    int failed;
} buffer_t;

typedef struct {
    unsigned char *bits; /* 1 bit per pixel, 1 = black */
    unsigned width, height, stride;
} bitmap_t;

static volatile sig_atomic_t is_cancelled = 0;

static void on_cancel(int sig) { (void)sig; is_cancelled = 1; }

static void buffer_append(unsigned char *chunk, size_t len, void *ctx)
{
    buffer_t *buf = ctx;
    if (buf->failed) return;
    if (buf->size + len > buf->capacity) {
        size_t capacity = buf->capacity ? buf->capacity : INITIAL_BUFFER;
        while (capacity < buf->size + len) capacity *= 2;
        unsigned char *grown = realloc(buf->data, capacity);
        if (!grown) { buf->failed = 1; return; }
        buf->data = grown;
        buf->capacity = capacity;
    }
    memcpy(buf->data + buf->size, chunk, len);
    buf->size += len;
}

/* Returns the printer's paper name, or NULL if the size is not supported. */
static const char *paper_name(const cups_page_header2_t *h)
{
    static const struct { const char *name; int width, length; } papers[] = {
        {"A4", 595, 842},  {"LETTER", 612, 792}, {"LEGAL", 612, 1008},
        {"A5", 420, 595},  {"A6", 297, 420},     {"B5", 516, 729},
        {"B6", 363, 516},  {"MONARCH", 279, 540},
    };
    const int tolerance = 2; /* points */
    for (size_t i = 0; i < sizeof papers / sizeof *papers; i++)
        if (abs((int)h->PageSize[0] - papers[i].width) <= tolerance &&
            abs((int)h->PageSize[1] - papers[i].length) <= tolerance)
            return papers[i].name;
    return NULL;
}

static unsigned to_pixels(double points, unsigned dpi)
{
    return points <= 0 ? 0 : (unsigned)(points * dpi / POINTS_PER_INCH + 0.5);
}

static int is_supported(const cups_page_header2_t *h)
{
    return h->cupsBitsPerPixel == 1 && h->cupsColorSpace == CUPS_CSPACE_K &&
           h->HWResolution[0] == 600 && h->HWResolution[1] == 600 &&
           h->cupsWidth > 0 && h->cupsWidth <= MAX_PAGE_PIXELS &&
           h->cupsHeight > 0 && h->cupsHeight <= MAX_PAGE_PIXELS &&
           h->PageSize[0] > 0 && h->PageSize[1] > 0 &&
           h->cupsBytesPerLine >= (h->cupsWidth + 7) / 8;
}

/*
 * Reads one page into a full-paper bitmap. CUPS only rasterises the imageable
 * area, whereas the printer expects the whole sheet, so margins are restored.
 * The left margin is rounded to 8 pixels (at most 0.17 mm of error).
 */
static int read_page(cups_raster_t *ras, const cups_page_header2_t *h, bitmap_t *page)
{
    const unsigned dpi = h->HWResolution[0];
    const unsigned row_bytes = (h->cupsWidth + 7) / 8;
    unsigned left = 0, top = 0;

    page->width = to_pixels(h->PageSize[0], dpi);
    page->height = to_pixels(h->PageSize[1], dpi);
    if (h->cupsWidth < page->width)
        left = (to_pixels(h->ImagingBoundingBox[0], dpi) + 4) / 8;
    else
        page->width = h->cupsWidth;
    if (h->cupsHeight < page->height)
        top = to_pixels((double)h->PageSize[1] - h->ImagingBoundingBox[3], dpi);
    else
        page->height = h->cupsHeight;

    page->stride = (page->width + 7) / 8;
    page->bits = calloc(page->height, page->stride);
    unsigned char *line = malloc(h->cupsBytesPerLine);
    int ok = page->bits && line;
    if (!ok) fputs("ERROR: Out of memory reading page\n", stderr);

    for (unsigned y = 0; ok && y < h->cupsHeight; y++) {
        if (cupsRasterReadPixels(ras, line, h->cupsBytesPerLine) != h->cupsBytesPerLine) {
            fprintf(stderr, "ERROR: Truncated raster data at line %u\n", y);
            ok = 0;
            break;
        }
        if (top + y >= page->height || left >= page->stride) continue;
        unsigned room = page->stride - left;
        memcpy(page->bits + (size_t)(top + y) * page->stride + left, line,
               row_bytes < room ? row_bytes : room);
    }
    free(line);
    if (!ok) { free(page->bits); page->bits = NULL; }
    return ok;
}

static unsigned long count_dots(const bitmap_t *page)
{
    unsigned long dots = 0;
    const size_t size = (size_t)page->stride * page->height;
    for (size_t i = 0; i < size; i++) dots += (unsigned)__builtin_popcount(page->bits[i]);
    return dots;
}

static int write_page(const cups_page_header2_t *h, const char *paper, bitmap_t *page)
{
    struct jbg_enc_state enc;
    buffer_t jbig = {0};
    unsigned char *planes[1] = {page->bits};

    jbg_enc_init(&enc, page->width, page->height, 1, planes, buffer_append, &jbig);
    jbg_enc_options(&enc, JBIG_ORDER, JBIG_OPTIONS, 0, 0, -1);
    jbg_enc_out(&enc);
    jbg_enc_free(&enc);
    if (jbig.failed || jbig.size == 0) {
        fputs("ERROR: JBIG compression failed\n", stderr);
        free(jbig.data);
        return 0;
    }

    printf("@PJL SET PAGESTATUS=START\r\n"
           "@PJL SET COPIES=1\r\n"
           "@PJL SET MEDIASOURCE=%s\r\n"
           "@PJL SET MEDIATYPE=PLAINRECYCLE\r\n"
           "@PJL SET PAPER=%s\r\n"
           "@PJL SET PAPERWIDTH=%u\r\n"
           "@PJL SET PAPERLENGTH=%u\r\n"
           "@PJL SET RESOLUTION=%u\r\n"
           "@PJL SET IMAGELEN=%zu\r\n",
           h->MediaPosition == 1 ? "MANUALFEED" : "TRAY1", paper,
           page->width, page->height, h->HWResolution[0], jbig.size);
    fwrite(jbig.data, 1, jbig.size, stdout);
    printf("@PJL SET DOTCOUNT=%lu\r\n@PJL SET PAGESTATUS=END\r\n", count_dots(page));
    free(jbig.data);
    return fflush(stdout) == 0 && !ferror(stdout);
}

/* User names come from the job, so keep only characters that are safe in PJL. */
static void write_job_header(const char *user)
{
    char safe_user[MAX_USER_LEN + 1], timestamp[32] = "1970/01/01 00:00:00";
    size_t n = 0;
    for (; *user && n < MAX_USER_LEN; user++)
        if (*user > ' ' && *user < 0x7f && *user != '"') safe_user[n++] = *user;
    safe_user[n] = '\0';

    time_t now = time(NULL);
    struct tm *local = localtime(&now);
    if (local) strftime(timestamp, sizeof timestamp, "%Y/%m/%d %H:%M:%S", local);

    fputs(UEL "@PJL\r\n", stdout); /* contains a literal % */
    printf("@PJL SET TIMESTAMP=%s\r\n"
           "@PJL SET FILENAME=Document\r\n"
           "@PJL SET COMPRESS=JBIG\r\n"
           "@PJL SET USERNAME=%s\r\n"
           "@PJL SET COVER=OFF\r\n"
           "@PJL SET HOLD=OFF\r\n", timestamp, n ? safe_user : "unknown");
}

static int print_pages(cups_raster_t *ras, const char *user, int *pages)
{
    cups_page_header2_t h;
    while (!is_cancelled && cupsRasterReadHeader2(ras, &h)) {
        const char *paper = paper_name(&h);
        bitmap_t page = {0};
        if (!is_supported(&h) || !paper) {
            fprintf(stderr, "ERROR: Unsupported page: %ux%u pt, %u dpi, %u bpp, colour space %u\n",
                    h.PageSize[0], h.PageSize[1], h.HWResolution[0],
                    h.cupsBitsPerPixel, (unsigned)h.cupsColorSpace);
            return 0;
        }
        if (!read_page(ras, &h, &page)) return 0;
        if (*pages == 0) write_job_header(user);
        int ok = write_page(&h, paper, &page);
        free(page.bits);
        if (!ok) return 0;
        fprintf(stderr, "PAGE: %d 1\n", ++*pages);
    }
    return 1;
}

int main(int argc, char *argv[])
{
    if (argc < 6 || argc > 7) {
        fprintf(stderr, "Usage: %s job-id user title copies options [file]\n", argv[0]);
        return 1;
    }
    int fd = argc == 7 ? open(argv[6], O_RDONLY) : STDIN_FILENO;
    if (fd < 0) { perror("ERROR: Unable to open raster file"); return 1; }

    signal(SIGPIPE, SIG_IGN);
    signal(SIGTERM, on_cancel);

    cups_raster_t *ras = cupsRasterOpen(fd, CUPS_RASTER_READ);
    if (!ras) { fputs("ERROR: Unable to read raster stream\n", stderr); return 1; }

    int pages = 0;
    int ok = print_pages(ras, argv[2], &pages);
    if (pages > 0) {
        fputs("@PJL EOJ\r\n" UEL, stdout);
        if (fflush(stdout) != 0) ok = 0;
    } else if (!is_cancelled) {
        fputs("ERROR: No pages were printed\n", stderr);
        ok = 0;
    }
    cupsRasterClose(ras);
    if (fd != STDIN_FILENO) close(fd);
    return ok ? 0 : 1;
}
