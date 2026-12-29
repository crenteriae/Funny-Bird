#include "png_decode.h"

#include <png.h>
#include <setjmp.h>
#include <stdlib.h>
#include <string.h>

typedef struct {
  const uint8_t *data;
  size_t size;
  size_t offset;
} png_memory_reader;

// yields input to the libpng reader
static void read_from_memory(png_structp png_ptr, png_bytep out,
                             png_size_t count) {
  png_memory_reader *reader = (png_memory_reader *)png_get_io_ptr(png_ptr);
  if (count > reader->size - reader->offset) {
    png_error(png_ptr, "unexpected end of PNG data");
    return;
  }
  memcpy(out, reader->data + reader->offset, count);
  reader->offset += count;
}

int fb_decode_png(const void *data, size_t size, uint32_t *out_width,
                  uint32_t *out_height, uint8_t **out_pixels) {
  if (data == NULL || out_width == NULL || out_height == NULL ||
      out_pixels == NULL) {
    return -1;
  }
  // png_sig_cmp checks the 8 byte PNG signature
  if (size < 8 || png_sig_cmp((png_const_bytep)data, 0, 8) != 0) {
    return -1;
  }

  // png_create_read_struct returns an internal state struct of
  // encoding/decoding for use in libpng. the library needs both this struct nad
  // png metadata created below
  png_structp png_ptr =
      png_create_read_struct(PNG_LIBPNG_VER_STRING, NULL, NULL, NULL);
  if (png_ptr == NULL)
    return -1;

  png_infop info_ptr = png_create_info_struct(png_ptr);
  if (info_ptr == NULL) {
    png_destroy_read_struct(&png_ptr, NULL, NULL);
    return -1;
  }

  // setjmp will save a jump point a la goto anre return 0 the first time.
  // it is important that these values survive longjmp without mutating
  // thus they are volatile
  png_bytep *volatile row_pointers = NULL;
  uint8_t *volatile pixels = NULL;
  int result = -1;

  // setjmp will return 0 the first time it is executed. if libpng later
  // encounters an error it will return here with a non-zero result
  if (setjmp(png_jmpbuf(png_ptr)) != 0) {
    free(row_pointers);
    free(pixels);
    png_destroy_read_struct(&png_ptr, &info_ptr, NULL);
    return -1;
  }

  png_memory_reader reader = {
      .data = (const uint8_t *)data,
      .size = size,
      .offset = 0,
  };
  png_set_read_fn(png_ptr, &reader, read_from_memory);

  png_uint_32 width = 0;
  png_uint_32 height = 0;
  int bit_depth = 0;
  int color_type = 0;
  // parses PNG headers
  png_read_info(png_ptr, info_ptr);
  // parses basic properties e.g. width height bit depth and so on
  png_get_IHDR(png_ptr, info_ptr, &width, &height, &bit_depth, &color_type,
               NULL, NULL, NULL);

  // do we have a transparency chunk?
  // PNG can set transparency both by the alpha channel and a tRNS chunk if the
  // alpha channel is absent
  const int has_trns = png_get_valid(png_ptr, info_ptr, PNG_INFO_tRNS) != 0;
  // check for sane image size. no zero-sized images, no integer overflow on
  // width (pixel count * 4 image channgels), no total image size overflow (w *
  // h * 4), no overflow when allocating the row pointer array later on
  if (width == 0 || height == 0 || width > UINT32_MAX / 4 ||
      height > UINT32_MAX / (width * 4) ||
      (size_t)height > SIZE_MAX / sizeof(png_bytep)) {
    png_destroy_read_struct(&png_ptr, &info_ptr, NULL);
    return -1;
  }

  // normalize every supported PNG color type to 8-bit RGBA
  // every pixel becomes 4 bytes (R, G, B, A)
  if (bit_depth == 16)
    png_set_strip_16(png_ptr);
  png_set_palette_to_rgb(png_ptr);
  png_set_expand_gray_1_2_4_to_8(png_ptr);
  if (color_type == PNG_COLOR_TYPE_GRAY ||
      color_type == PNG_COLOR_TYPE_GRAY_ALPHA) {
    png_set_gray_to_rgb(png_ptr);
  }
  png_set_tRNS_to_alpha(png_ptr);
  if ((color_type & PNG_COLOR_MASK_ALPHA) == 0 && !has_trns) {
    png_set_add_alpha(png_ptr, 0xff, PNG_FILLER_AFTER);
  }
  png_set_interlace_handling(png_ptr);
  png_read_update_info(png_ptr, info_ptr);

  // did normalization succeed?
  if (png_get_channels(png_ptr, info_ptr) != 4 ||
      png_get_bit_depth(png_ptr, info_ptr) != 8) {
    png_destroy_read_struct(&png_ptr, &info_ptr, NULL);
    return -1;
  }

  const size_t rowbytes = png_get_rowbytes(png_ptr, info_ptr);
  const size_t total = rowbytes * (size_t)height;
  pixels = (uint8_t *)malloc(total);
  row_pointers = (png_bytep *)malloc((size_t)height * sizeof(png_bytep));
  if (pixels == NULL || row_pointers == NULL)
    goto done;

  for (png_uint_32 y = 0; y < height; y++) {
    row_pointers[y] = pixels + (size_t)y * rowbytes;
  }
  png_read_image(png_ptr, row_pointers);
  png_read_end(png_ptr, NULL);

  *out_width = (uint32_t)width;
  *out_height = (uint32_t)height;
  *out_pixels = pixels;
  pixels = NULL; // transfer ownership to caller
  result = 0;

done:
  free(row_pointers);
  free(pixels);
  png_destroy_read_struct(&png_ptr, &info_ptr, NULL);
  return result;
}

void fb_free_png_pixels(void *pixels) { free(pixels); }
