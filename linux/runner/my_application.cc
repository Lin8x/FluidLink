#include "my_application.h"

#include <flutter_linux/flutter_linux.h>
#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#include <X11/Xatom.h>
#endif
#include <limits.h>
#include <unistd.h>

#include "flutter/generated_plugin_registrant.h"
#include "pill.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// The app's icon (data/flutter_assets/assets/icon.png next to the executable), so the window
// shows it even when no menu entry is installed (an AppImage that was just downloaded).
static gchar* bundled_icon_path() {
  char exe[PATH_MAX];
  ssize_t n = readlink("/proc/self/exe", exe, sizeof(exe) - 1);
  if (n <= 0) return nullptr;
  exe[n] = 0;
  g_autofree gchar* dir = g_path_get_dirname(exe);
  return g_build_filename(dir, "data", "flutter_assets", "assets", "icon.png", nullptr);
}

// Plasma draws the title bar itself; ask for its dark colour scheme so the frame matches the
// app instead of a light grey border around a black window.
static void ask_dark_decoration(GtkWidget* widget, gpointer) {
#ifdef GDK_WINDOWING_X11
  GdkWindow* gw = gtk_widget_get_window(widget);
  if (gw == nullptr || !GDK_IS_X11_WINDOW(gw)) return;
  const gchar* schemes[] = {"/usr/share/color-schemes/BreezeDark.colors", "/usr/local/share/color-schemes/BreezeDark.colors"};
  for (const gchar* scheme : schemes) {
    if (!g_file_test(scheme, G_FILE_TEST_EXISTS)) continue;
    Display* dpy = GDK_WINDOW_XDISPLAY(gw);
    Atom prop = XInternAtom(dpy, "_KDE_NET_WM_COLOR_SCHEME", False);
    XChangeProperty(dpy, GDK_WINDOW_XID(gw), prop, XA_STRING, 8, PropModeReplace,
                    reinterpret_cast<const unsigned char*>(scheme), static_cast<int>(strlen(scheme)));
    break;
  }
#endif
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);

  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  g_signal_connect(window, "realize", G_CALLBACK(ask_dark_decoration), nullptr);
  gtk_window_set_default_size(window, 1280, 720);

  // If you want to use a header bar, uncomment the following lines.
  // Header bars are commonly used in GNOME based desktop environments and
  // allow additional widgets to be added to the title bar.
  // See https://docs.gtk.org/gtk3/class.HeaderBar.html
  // GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
  // gtk_widget_show(GTK_WIDGET(header_bar));
  // gtk_header_bar_set_show_close_button(header_bar, TRUE);
  // gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));

  gtk_window_set_title(window, "FluidLink");

  // Dark GTK pieces (and no grey around the Flutter view before its first frame).
  g_object_set(gtk_settings_get_default(), "gtk-application-prefer-dark-theme", TRUE, nullptr);
  g_autoptr(GtkCssProvider) css = gtk_css_provider_new();
  gtk_css_provider_load_from_data(css, "window { background-color: #000000; }", -1, nullptr);
  gtk_style_context_add_provider_for_screen(gdk_screen_get_default(), GTK_STYLE_PROVIDER(css),
                                            GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);

  g_autofree gchar* icon = bundled_icon_path();
  if (icon != nullptr && g_file_test(icon, G_FILE_TEST_EXISTS)) {
    // The source is 1024 px, too big for an X11 window icon: hand over the usual sizes.
    g_autoptr(GdkPixbuf) full = gdk_pixbuf_new_from_file(icon, nullptr);
    if (full != nullptr) {
      GList* icons = nullptr;
      const int sizes[] = {16, 24, 32, 48, 64, 128, 256};
      for (int size : sizes) {
        icons = g_list_append(icons, gdk_pixbuf_scale_simple(full, size, size, GDK_INTERP_BILINEAR));
      }
      gtk_window_set_default_icon_list(icons);
      gtk_window_set_icon_list(window, icons);
      g_list_free_full(icons, g_object_unref);
    }
  }

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  // Background defaults to black, override it here if necessary, e.g. #00000000
  // for transparent.
  gdk_rgba_parse(&background_color, "#000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));
  pill_register(fl_engine_get_binary_messenger(fl_view_get_engine(view)));

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application startup.

  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_NON_UNIQUE, nullptr));
}
