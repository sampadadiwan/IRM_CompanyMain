require "administrate/field/boolean"

# An on/off setting in Admin › Entity settings drawn as the app's iOS-style switch (never a bare checkbox), with a hint under it
# (add-jarvis-slow-brain D47: "Jarvis voice answers"). `hint:` is passed in the dashboard's options.
class JarvisToggleField < Administrate::Field::Boolean
  def hint = options[:hint]
end
