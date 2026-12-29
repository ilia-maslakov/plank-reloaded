//
// Copyright (C) 2024 Plank Reloaded Developers
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program.  If not, see <http://www.gnu.org/licenses/>.
//

using Plank;

namespace Docky {
  public class ClockDockItem : DockletItem {
    private const string THEME_BASE_URI = "resource://" + Docky.G_RESOURCE_PATH + "/themes/";
    private const string DEFAULT_THEME = "Default";
    private const string DEFAULT_24H_THEME = "Default24";

    private const double SHADOW_OPACITY = 0.4;
    // Digital clock: the space between the time and the date, as part of the
    // icon's size
    private const double LINE_GAP = 0.1;
    private const double FONT_MEASURE_SIZE = 100.0;

    // SVG resources
    private const string SVG_DROP_SHADOW = "/clock-drop-shadow.svg";
    private const string SVG_FACE_SHADOW = "/clock-face-shadow.svg";
    private const string SVG_FACE = "/clock-face.svg";
    private const string SVG_MARKS = "/clock-marks.svg";
    private const string SVG_GLASS = "/clock-glass.svg";
    private const string SVG_FRAME = "/clock-frame.svg";

    private Pango.Layout layout;
    private uint timer_id;
    private int minute;
    private string current_theme;
    ClockDockCalendar calendar;

    private Cairo.ImageSurface? dial_background = null;
    private Cairo.ImageSurface? dial_overlay = null;
    private int dial_size = 0;
    private string dial_theme = "";

    private ClockPreferences prefs {
      get { return (ClockPreferences) Prefs; }
    }

    public ClockDockItem.with_dockitem_file(GLib.File file) {
      GLib.Object(Prefs: new ClockPreferences.with_file(file));
    }

    construct {
      notify["Container"].connect(handle_container_changed);

      setup_layout();
      setup_icon();
      connect_preferences();
      schedule_next_tick();
    }

    private void handle_container_changed() {
      if (Container == null) {
        removed_from_dock();
      }
    }

    // Teardown must not rely solely on the destructor: the re-arming timer
    // holds a reference to this item, so it must be removed when the item
    // leaves its dock or the item can never finalize
    private void removed_from_dock() {
      cleanup();

      if (calendar != null) {
        calendar.destroy();
      }
    }

    ~ClockDockItem() {
      cleanup();
    }

    private void setup_layout() {
      layout = new Pango.Layout(Gdk.pango_context_get());
      var style_context = new Gtk.StyleContext();
      var font_description = new Pango.FontDescription();

      style_context.get(style_context.get_state(), Gtk.STYLE_PROPERTY_FONT, &font_description);
      font_description.set_weight(Pango.Weight.BOLD);
      // Narrow digits are taller in the same width; a font without them
      // keeps its normal ones
      font_description.set_stretch(Pango.Stretch.CONDENSED);
      layout.set_font_description(font_description);
    }

    private void setup_icon() {
      Icon = "clock";

      Text = format_time_tooltip(new DateTime.now_local(), prefs.ShowMilitary);
      update_theme(prefs.ShowMilitary);
    }

    private void connect_preferences() {
      prefs.notify["ShowMilitary"].connect(handle_prefs_changed);
      prefs.notify["ShowDate"].connect(handle_prefs_changed);
      prefs.notify["ShowDigital"].connect(handle_prefs_changed);
    }

    private void schedule_next_tick() {
      // Wake at the next minute boundary instead of polling every second;
      // recomputing now() each fire keeps DST and clock changes correct
      var now = new DateTime.now_local();
      timer_id = Gdk.threads_add_timeout_seconds(60 - (uint) now.get_second(), () => {
        timer_id = 0;
        check_minute_changed();
        schedule_next_tick();
        return false;
      });
    }

    private void cleanup() {
      if (timer_id > 0U) {
        GLib.Source.remove(timer_id);
        timer_id = 0U;
      }

      prefs.notify["ShowMilitary"].disconnect(handle_prefs_changed);
      prefs.notify["ShowDate"].disconnect(handle_prefs_changed);
      prefs.notify["ShowDigital"].disconnect(handle_prefs_changed);
    }

    private void update_theme(bool military) {
      current_theme = THEME_BASE_URI + (military ? DEFAULT_24H_THEME : DEFAULT_THEME);
    }

    private void check_minute_changed() {
      var now = new DateTime.now_local();
      if (minute != now.get_minute()) {
        reset_icon_buffer();
        minute = now.get_minute();
      }
    }

    private void handle_prefs_changed() {
      update_theme(prefs.ShowMilitary);
      reset_icon_buffer();
    }

    protected override AnimationType on_clicked(PopupButton button, Gdk.ModifierType mod, uint32 event_time) {
      if (calendar == null) {
        calendar = new ClockDockCalendar();

        unowned DockController? controller = get_dock();
        if (controller != null) {
          calendar.place_beside(controller, this);
        }

        calendar.destroy.connect(() => {
          calendar = null;
        });
        calendar.present_with_time(event_time);
      } else {
        calendar.destroy();
      }
      return AnimationType.NONE;
    }

    protected override void draw_icon(Surface surface) {
      var now = new DateTime.now_local();

      Text = format_time_tooltip(now, prefs.ShowMilitary);

      var size = int.max(surface.Width, surface.Height);
      if (prefs.ShowDigital) {
        render_digital_clock(surface, now);
      } else {
        render_analog_clock(surface.Context, now, size);
      }
    }

    private void render_file_onto_context(Cairo.Context cr, string uri, int size) {
      var pbuf = DrawingService.load_icon(uri, size, size);
      if (pbuf != null) {
        Gdk.cairo_set_source_pixbuf(cr, pbuf, 0, 0);
        cr.paint();
      }
    }

    private string format_time_text(DateTime now, bool military) {
      if (military) {
        return now.format("%H:%M");
      }

      int hour = now.get_hour() % 12;
      if (hour == 0) {
        hour = 12;
      }
      return "%d:%s".printf(
                            hour,
                            now.format("%M %p")
      ).strip();
    }

    private string format_time_tooltip(DateTime now, bool military) {
      if (military) {
        // Translators: strftime format for the 24h tooltip, e.g. "Tue, Jul 08 14:05"
        return now.format(_("%a, %b %d %H:%M")).strip();
      }

      // Translators: strftime format for the 12h tooltip, e.g. "Tue, Jul 08 02:05 PM"
      return now.format(_("%a, %b %d %I:%M %p")).strip();
    }

    private void render_digital_clock(Surface surface, DateTime now) {
      unowned Cairo.Context cr = surface.Context;

      // The shadow takes a pixel at the right and the bottom
      double width = surface.Width - 1.0;
      double height = surface.Height - 1.0;

      string time_text = format_time_text(now, prefs.ShowMilitary);
      Pango.Rectangle time_ink;
      double time_size = fit_text(time_text, width, height, out time_ink);
      double time_height = scale_ink(time_ink.height, time_size);

      if (!prefs.ShowDate) {
        draw_text(cr, time_text, time_size, width, time_ink, (height - time_height) / 2.0, { 1.0, 1.0, 1.0, 1.0 });
        return;
      }

      // Translators: strftime format for the date below the digital clock, e.g. "Jul 08"
      // xgettext:no-c-format
      string date_text = now.format(_("%b %d")).strip();
      Pango.Rectangle date_ink;
      // As wide as the time, but never taller
      double date_size = fit_text(date_text, width, time_height, out date_ink);
      double date_height = scale_ink(date_ink.height, date_size);

      // Both lines shrink together where they are too tall for the icon
      double gap = height * LINE_GAP;
      double shrink = double.min(1.0, (height - gap) / (time_height + date_height));
      time_size *= shrink;
      time_height *= shrink;
      date_size *= shrink;
      date_height *= shrink;

      double top = (height - time_height - gap - date_height) / 2.0;
      draw_text(cr, time_text, time_size, width, time_ink, top, { 1.0, 1.0, 1.0, 1.0 });
      draw_text(cr, date_text, date_size, width, date_ink, top + time_height + gap, get_date_color());
    }

    // The accent color of the desktop's theme, lightened to read on a dark dock
    private Gdk.RGBA get_date_color() {
      Gdk.RGBA color;
      if (!new Gtk.StyleContext().lookup_color("theme_selected_bg_color", out color)) {
        return { 1.0, 1.0, 1.0, 1.0 };
      }

      color.red += (1.0 - color.red) * 0.2;
      color.green += (1.0 - color.green) * 0.2;
      color.blue += (1.0 - color.blue) * 0.2;
      color.alpha = 1.0;
      return color;
    }

    private Pango.Layout create_text_layout(string text, double font_size) {
      var text_layout = new Pango.Layout(layout.get_context());
      var font_description = layout.get_font_description().copy();
      font_description.set_absolute_size(font_size * Pango.SCALE);
      text_layout.set_font_description(font_description);
      text_layout.set_text(text, -1);
      return text_layout;
    }

    // The font size a text fills the given space with. It is measured with
    // zeros for its digits, so the size stays the same as the time goes on
    private double fit_text(string text, double width, double height, out Pango.Rectangle ink) {
      var measured = new StringBuilder();
      unichar c;
      for (int i = 0; text.get_next_char(ref i, out c);) {
        measured.append_unichar(c.isdigit() ? '0' : c);
      }

      Pango.Rectangle logical;
      create_text_layout(measured.str, FONT_MEASURE_SIZE).get_extents(out ink, out logical);
      if (ink.width <= 0 || ink.height <= 0) {
        return 1.0;
      }

      return FONT_MEASURE_SIZE * Pango.SCALE * double.min(width / ink.width, height / ink.height);
    }

    // An extent measured by fit_text(), in pixels at a font size
    private static double scale_ink(int extent, double font_size) {
      return extent / (double) Pango.SCALE * font_size / FONT_MEASURE_SIZE;
    }

    // Draws a line centered in the width, with the top of its ink, as
    // fit_text() measured it, at the given height
    private void draw_text(Cairo.Context cr, string text, double font_size, double width,
                           Pango.Rectangle measured_ink, double top, Gdk.RGBA color) {
      var text_layout = create_text_layout(text, font_size);
      Pango.Rectangle ink, logical;
      text_layout.get_extents(out ink, out logical);

      double x = (width - ink.width / (double) Pango.SCALE) / 2.0 - ink.x / (double) Pango.SCALE;
      double y = top - scale_ink(measured_ink.y, font_size);

      // Drop shadow
      cr.move_to(x + 1.0, y + 1.0);
      cr.set_source_rgba(0, 0, 0, SHADOW_OPACITY);
      Pango.cairo_show_layout(cr, text_layout);

      cr.move_to(x, y);
      Gdk.cairo_set_source_rgba(cr, color);
      Pango.cairo_show_layout(cr, text_layout);
    }

    private void render_analog_clock(Cairo.Context cr, DateTime now, int size) {
      int center = size / 2;
      var radius = center;

      ensure_dial_surfaces(radius * 2);

      cr.set_source_surface(dial_background, 0, 0);
      cr.paint();

      cr.translate(center, center);

      // Draw clock hands
      render_clock_hands(cr, now, size, radius);

      cr.translate(-center, -center);

      cr.set_source_surface(dial_overlay, 0, 0);
      cr.paint();
    }

    // Only the hands change between redraws; the six SVG layers get
    // rasterized once per size and theme instead of every minute
    private void ensure_dial_surfaces(int size) {
      if (dial_background != null && dial_size == size && dial_theme == current_theme) {
        return;
      }

      dial_size = size;
      dial_theme = current_theme;

      dial_background = new Cairo.ImageSurface(Cairo.Format.ARGB32, size, size);
      var bg_cr = new Cairo.Context(dial_background);
      render_file_onto_context(bg_cr, current_theme + SVG_DROP_SHADOW, size);
      render_file_onto_context(bg_cr, current_theme + SVG_FACE_SHADOW, size);
      render_file_onto_context(bg_cr, current_theme + SVG_FACE, size);
      render_file_onto_context(bg_cr, current_theme + SVG_MARKS, size);

      dial_overlay = new Cairo.ImageSurface(Cairo.Format.ARGB32, size, size);
      var ov_cr = new Cairo.Context(dial_overlay);
      render_file_onto_context(ov_cr, current_theme + SVG_GLASS, size);
      render_file_onto_context(ov_cr, current_theme + SVG_FRAME, size);
    }

    private void render_clock_hands(Cairo.Context cr, DateTime now, int size, int radius) {
      // Draw minute hand
      cr.set_source_rgba(0.15, 0.15, 0.15, 1);
      cr.set_line_width(double.max(1.0, size / 48.0));
      cr.set_line_cap(Cairo.LineCap.ROUND);

      double minute_rotation = Math.PI * (now.get_minute() / 30.0 + 1.0);
      draw_clock_hand(cr, minute_rotation, radius, 0.35, 0.15);

      // Draw hour hand
      cr.set_source_rgba(0, 0, 0, 1);
      var total_hours = current_theme.has_suffix("24") ? 24.0 : 12.0;
      double hour_rotation = Math.PI * (
                                        (now.get_hour() % (int) total_hours) / (total_hours / 2.0)
                                        + now.get_minute() / (30.0 * total_hours) + 1.0
      );
      draw_clock_hand(cr, hour_rotation, radius, 0.5, 0.15);
    }

    private void draw_clock_hand(Cairo.Context cr, double rotation,
                                 int radius, double length_factor, double offset_factor) {
      cr.rotate(rotation);
      cr.move_to(0, radius - radius * length_factor);
      cr.line_to(0, 0 - radius * offset_factor);
      cr.stroke();
      cr.rotate(-rotation);
    }

    public override Gee.ArrayList<Gtk.MenuItem> get_menu_items() {
      var items = new Gee.ArrayList<Gtk.MenuItem> ();

      add_menu_item(items, _("Di_gital Clock"), prefs.ShowDigital, () => {
        prefs.ShowDigital = !prefs.ShowDigital;
        return true;
      });

      add_menu_item(items, _("24-Hour _Clock"), prefs.ShowMilitary, () => {
        prefs.ShowMilitary = !prefs.ShowMilitary;
        return true;
      });

      add_menu_item(items, _("Show _Date"), prefs.ShowDate, () => {
        prefs.ShowDate = !prefs.ShowDate;
        return true;
      }, prefs.ShowDigital);

      return items;
    }

    private void add_menu_item(Gee.ArrayList<Gtk.MenuItem> items, string label,
                               bool active, owned GLib.SourceFunc callback,
                               bool sensitive = true) {
      var item = new Gtk.CheckMenuItem.with_mnemonic(label);
      item.active = active;
      item.sensitive = sensitive;
      item.activate.connect(() => {
        callback();
      });
      items.add(item);
    }
  }
}
