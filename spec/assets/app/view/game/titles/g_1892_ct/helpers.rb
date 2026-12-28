# frozen_string_literal: true

require_relative '../../../../../../lib/engine/game/g_1892_ct/helpers'

module G1892CTViewSpecHelpers
  include G1892CTSpecHelpers

  def strings(node, found = [])
    case node
    when String
      found << node
    when Array
      node.each { |part| strings(part, found) }
    end
    found
  end

  def cells(node)
    strings(node).grep_v(/\A(td|tr|th|table)\b/)
  end

  def render_nodes_as_arrays(component)
    allow(component).to receive(:h) { |tag, props = {}, children = nil| [tag, props, children] }
  end
end
