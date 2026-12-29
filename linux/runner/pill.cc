#include "pill.h"

#include <cstring>

static FlMethodChannel* channel = nullptr;
static GtkWidget* bar = nullptr;
static GtkWidget* label = nullptr;
static guint timer = 0;

static void on_stop(GtkButton*, gpointer) {
  fl_method_channel_invoke_method(channel, "stop", nullptr, nullptr, nullptr, nullptr);
}

// Full-screen windows and menus can open above it.
static gboolean stay_on_top(gpointer) {
  if (bar != nullptr && gtk_widget_get_window(bar) != nullptr) gdk_window_raise(gtk_widget_get_window(bar));
  return G_SOURCE_CONTINUE;
}

// The top middle of the main screen.
static void place(GtkWidget* w, GtkAllocation* size, gpointer) {
  GdkDisplay* d = gtk_widget_get_display(w);
  GdkMonitor* m = gdk_display_get_primary_monitor(d);
  if (m == nullptr) m = gdk_display_get_monitor(d, 0);
  if (m == nullptr) return;
  GdkRectangle r;
  gdk_monitor_get_geometry(m, &r);
  gtk_window_move(GTK_WINDOW(w), r.x + (r.width - size->width) / 2, r.y + 8);
}

static void hide() {
  if (timer != 0) g_source_remove(timer);
  timer = 0;
  if (bar != nullptr) gtk_widget_destroy(bar);
  bar = nullptr;
  label = nullptr;
}

static void show(const gchar* text) {
  if (bar != nullptr) {
    gtk_label_set_text(GTK_LABEL(label), text);
    return;
  }
  bar = gtk_window_new(GTK_WINDOW_POPUP);
  gtk_window_set_type_hint(GTK_WINDOW(bar), GDK_WINDOW_TYPE_HINT_NOTIFICATION);
  gtk_window_set_title(GTK_WINDOW(bar), "FluidLink");
  gtk_window_set_resizable(GTK_WINDOW(bar), FALSE);
  gtk_widget_set_name(bar, "fl-pill");
  g_autoptr(GtkCssProvider) css = gtk_css_provider_new();
  gtk_css_provider_load_from_data(css,
                                  "#fl-pill { background-color: #1b1b1f; border: 1px solid #55555c; }"
                                  "#fl-pill label { color: #ffffff; font-size: 14px; }"
                                  "#fl-pill button { background: #b3261e; border: none; box-shadow: none; text-shadow: none; padding: 4px 14px; }",
                                  -1, nullptr);
  gtk_style_context_add_provider_for_screen(gtk_widget_get_screen(bar), GTK_STYLE_PROVIDER(css), GTK_STYLE_PROVIDER_PRIORITY_APPLICATION + 1);
  GtkWidget* box = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 14);
  g_object_set(box, "margin-start", 16, "margin-end", 8, "margin-top", 6, "margin-bottom", 6, nullptr);
  label = gtk_label_new(text);
  gtk_label_set_ellipsize(GTK_LABEL(label), PANGO_ELLIPSIZE_END);
  gtk_label_set_max_width_chars(GTK_LABEL(label), 60);
  GtkWidget* stop = gtk_button_new_with_label("Stop");
  g_signal_connect(stop, "clicked", G_CALLBACK(on_stop), nullptr);
  gtk_box_pack_start(GTK_BOX(box), label, TRUE, TRUE, 0);
  gtk_box_pack_start(GTK_BOX(box), stop, FALSE, FALSE, 0);
  gtk_container_add(GTK_CONTAINER(bar), box);
  g_signal_connect(bar, "size-allocate", G_CALLBACK(place), nullptr);
  gtk_widget_show_all(bar);
  timer = g_timeout_add_seconds(2, stay_on_top, nullptr);
}

static void on_call(FlMethodChannel*, FlMethodCall* call, gpointer) {
  const gchar* name = fl_method_call_get_name(call);
  if (strcmp(name, "show") == 0) {
    FlValue* args = fl_method_call_get_args(call);
    FlValue* text = args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP ? fl_value_lookup_string(args, "text") : nullptr;
    show(text != nullptr && fl_value_get_type(text) == FL_VALUE_TYPE_STRING ? fl_value_get_string(text) : "This PC is being used");
  } else if (strcmp(name, "hide") == 0) {
    hide();
  } else {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }
  fl_method_call_respond_success(call, nullptr, nullptr);
}

void pill_register(FlBinaryMessenger* messenger) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  channel = fl_method_channel_new(messenger, "fluidlink/pill", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel, on_call, nullptr, nullptr);
}
