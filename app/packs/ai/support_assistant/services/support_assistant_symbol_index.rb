# frozen_string_literal: true

require "prism"

# Where each class, module and method is defined in a code copy (symbols.json), so find_definition
# answers in one lookup instead of a search and a read (spike 0.2: 4 of 14 code lookups were
# "class X" searches).
#
# @see openspec/changes/add-support-assistant/design.md (card ⑤ Code tools)
module SupportAssistantSymbolIndex
  FILE_NAME = "symbols.json"

  module_function

  # @param root [Pathname, String] the copy
  # @return [Hash{String=>Array<Hash>}] name → [{ "path", "line", "kind" }]
  def build(root)
    root = File.expand_path(root.to_s)
    index = Hash.new { |hash, key| hash[key] = [] }
    Dir.glob(File.join(root, "**/*.rb")).each do |path|
      next unless File.file?(path)

      relative = path.delete_prefix("#{root}/")
      definitions(File.read(path)).each { |name, line, kind| index[name] << { "path" => relative, "line" => line, "kind" => kind } }
    end
    index
  end

  # Writes symbols.json into the copy.
  def write(root)
    File.write(File.join(root.to_s, FILE_NAME), JSON.generate(build(root)))
  end

  # @param source [String] Ruby source
  # @return [Array<Array(String, Integer, String)>] name, line and kind of each definition
  def definitions(source)
    result = Prism.parse(source)
    found = []
    walk(result.value, [], found)
    found
  rescue StandardError
    # A file Prism cannot read is simply not indexed
    []
  end

  # Depth-first over the tree, keeping the enclosing class/module names for "A::B" and "A#m".
  def walk(node, nesting, found)
    return unless node

    case node
    when Prism::ClassNode, Prism::ModuleNode
      name = node.constant_path.slice
      kind = node.is_a?(Prism::ClassNode) ? "class" : "module"
      full = (nesting + [name]).join("::")
      found << [name.split("::").last, node.location.start_line, kind]
      found << [full, node.location.start_line, kind] if full != name.split("::").last
      node.child_nodes.each { |child| walk(child, nesting + [name], found) }
      return
    when Prism::DefNode
      owner = nesting.join("::")
      separator = node.receiver ? "." : "#"
      found << [node.name.to_s, node.location.start_line, "method"]
      found << ["#{owner}#{separator}#{node.name}", node.location.start_line, "method"] if owner.present?
    end
    node.child_nodes.each { |child| walk(child, nesting, found) }
  end
end
