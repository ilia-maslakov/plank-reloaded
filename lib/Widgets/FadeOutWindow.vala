//
// Copyright (C) 2011-2012 Robert Dyer, Rico Tzschichholz
//
// This file is part of Plank.
//
// Plank is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Plank is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program.  If not, see <http://www.gnu.org/licenses/>.
//

namespace Plank {
  /**
   * Shows an icon taken off the dock shrinking and fading away where it was
   * let go.
   */
  internal class FadeOutWindow : CompositedWindow {
    // How long the icon takes to go, in microseconds, and the part of its
    // size it shrinks to
    const int64 DURATION = 250 * 1000;
    const double END_SCALE = 0.3;

    static FadeOutWindow? instance = null;

    public static unowned FadeOutWindow get_default () {
      if (instance == null)
        instance = new FadeOutWindow ();

      return instance;
    }

    Cairo.Surface? image = null;
    int size = 0;
    int64 start_time = 0;
    uint tick_id = 0U;

    public FadeOutWindow () {
      GLib.Object (type : Gtk.WindowType.POPUP, type_hint: Gdk.WindowTypeHint.DND);
    }

    construct
    {
      accept_focus = false;
      can_focus = false;

      // The animation is part of the dock, so rules for the dock cover it too
      role = DOCK_WINDOW_ROLE;
    }

    /**
     * Shows an icon going away.
     *
     * @param image the icon, a square
     * @param size the size of the icon in logical pixels
     * @param x the x coordinate of its center
     * @param y the y coordinate of its center
     */
    public void show_icon (Cairo.Surface image, int size, int x, int y) {
      stop ();

      // Without a compositor the icon would go in a black square
      if (!get_screen ().is_composited ())
        return;

      this.image = image;
      this.size = size;

      set_size_request (size, size);
      resize (size, size);
      move (x - size / 2, y - size / 2);

      start_time = 0;
      realize ();
      // The pointer is on the icon, but what lies under it takes the clicks
      input_shape_combine_region (new Cairo.Region ());
      show ();

      tick_id = add_tick_callback ((widget, clock) => {
        if (start_time == 0)
          start_time = clock.get_frame_time ();

        if (clock.get_frame_time () - start_time < DURATION) {
          queue_draw ();
          return true;
        }

        tick_id = 0U;
        stop ();
        return false;
      });
    }

    void stop () {
      if (tick_id > 0U) {
        remove_tick_callback (tick_id);
        tick_id = 0U;
      }

      hide ();
      image = null;
    }

    public override bool draw (Cairo.Context cr) {
      base.draw (cr);

      if (image == null)
        return Gdk.EVENT_STOP;

      var elapsed = (start_time == 0 ? 0 : get_frame_clock ().get_frame_time () - start_time);
      // Slow at first, as the icon is let go
      var progress = Math.pow ((elapsed / (double) DURATION).clamp (0.0, 1.0), 2.0);
      var scale = 1.0 - (1.0 - END_SCALE) * progress;

      cr.translate (size / 2.0, size / 2.0);
      cr.scale (scale, scale);
      cr.set_source_surface (image, -size / 2.0, -size / 2.0);
      cr.paint_with_alpha (1.0 - progress);

      return Gdk.EVENT_STOP;
    }
  }
}
