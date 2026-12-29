using Plank;

namespace Docky {
  /**
   * The calendar of the clock, a popup beside its icon. It closes with Escape,
   * a press elsewhere or another click on the clock.
   */
  public class ClockDockCalendar : Gtk.Window {
    // A layout switch takes the focus for a moment, too
    private const uint FOCUS_DELAY = 150;
    private const string CSS = """
      .clock-calendar { background: none; border: none; box-shadow: none; }
      .clock-calendar > box { padding: 8px; background-color: @theme_bg_color; border: 1px solid @borders; }
      .clock-calendar.rounded > box { border-radius: 12px; }
      .clock-calendar calendar { background: none; border: none; }
    """;

    private static Gtk.CssProvider? css_provider = null;

    private uint focus_timer_id = 0U;

    public ClockDockCalendar() {
      this.title = _("Calendar");
      this.decorated = false;
      this.resizable = false;
      this.skip_taskbar_hint = true;
      this.skip_pager_hint = true;
      this.type_hint = Gdk.WindowTypeHint.DIALOG;
      this.set_keep_above(true);
      // Lets window manager rules single out the calendar
      this.set_role("calendar");
      this.icon_name = "calendar";

      install_css(get_screen());
      get_style_context().add_class("clock-calendar");

      // Without a compositor the corners would be black
      var visual = get_screen().get_rgba_visual();
      if (visual != null && get_screen().is_composited()) {
        set_visual(visual);
        get_style_context().add_class("rounded");
      }

      var calendar = new Gtk.Calendar();
      calendar.set_size_request(300, -1);

      var box = new Gtk.Box(Gtk.Orientation.VERTICAL, 0);
      box.pack_start(calendar);
      box.show_all();
      this.add(box);

      key_press_event.connect((event) => {
        if (event.keyval != Gdk.Key.Escape) {
          return Gdk.EVENT_PROPAGATE;
        }
        destroy();
        return Gdk.EVENT_STOP;
      });
      focus_out_event.connect(() => {
        if (focus_timer_id == 0U) {
          focus_timer_id = Gdk.threads_add_timeout(FOCUS_DELAY, check_focus);
        }
        return Gdk.EVENT_PROPAGATE;
      });
      destroy.connect(() => {
        if (focus_timer_id > 0U) {
          GLib.Source.remove(focus_timer_id);
          focus_timer_id = 0U;
        }
      });
    }

    private static void install_css(Gdk.Screen screen) {
      if (css_provider != null) {
        return;
      }

      css_provider = new Gtk.CssProvider();
      try {
        css_provider.load_from_data(CSS);
        Gtk.StyleContext.add_provider_for_screen(screen, css_provider,
                                                 Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);
      } catch (Error e) {
        warning("Clock CSS: %s", e.message);
      }
    }

    private bool check_focus() {
      focus_timer_id = 0U;

      if (get_screen().get_active_window() != get_window()) {
        destroy();
      }

      return GLib.Source.REMOVE;
    }

    /**
     * Puts the window beside the dock's item, where the dock puts its menus.
     */
    public void place_beside(DockController dock, DockItem item) {
      Gtk.Requisition size;
      this.get_preferred_size(null, out size);

      int x, y;
      dock.position_manager.get_menu_position(item, size, out x, out y);

      var area = get_display().get_monitor_at_point(x + size.width / 2, y + size.height / 2).get_workarea();
      x = x.clamp(area.x, int.max(area.x, area.x + area.width - size.width));
      y = y.clamp(area.y, int.max(area.y, area.y + area.height - size.height));

      this.move(x, y);
    }
  }
}
