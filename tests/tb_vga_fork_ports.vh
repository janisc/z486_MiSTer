// The ports the native-VGA fork adds to the VGA block, for benches that connect it with .* (upstream's
// tb_vga_first_dot and tb_vga_corner_cases). Included right before the instance; every input held at its
// idle value: no dot-clock PLL, no TV output, no native framebuffer. The fork's own benches set them.
    logic dotclk = 0, dotclk_valid = 0;
    wire [2:0] vga_dot_rate; wire vga_dot_slaved, vga_dot_ce;
    wire vga_hsync_neg, vga_vsync_neg, vga_dac_565;
    logic vga_tvmode = 0, vga_vstretch = 0, vga_vzoom = 0, vga_vodd = 0;
    wire vga_lf_ce, vga_lf_nd, vga_lf_vsync, vga_lf_doublescan, vga_lf_dotdiv, vga_lf_rep2;
    logic fb_native = 0; logic [7:0] fb_pixel = 0; logic fb_native16 = 0, fb_native24 = 0; logic [23:0] fb_rgb = 0; logic fb_pix_ce = 0;
