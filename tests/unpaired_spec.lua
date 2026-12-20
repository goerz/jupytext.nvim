local util = require('tests.test_util')
local get_metadata = require('jupytext').get_metadata
local read_file = require('jupytext').read_file

describe('an unpaired .ipynb file', function()
  local notebooks = util.notebooks()
  print(notebooks)
  local ipynb_file = notebooks .. 'unpaired.ipynb'

  it('saves Markdown with an author list without losing notebook metadata', function()
    local path = util.notebooks() .. 'unpaired.ipynb'
    local plugin = require('jupytext')
    plugin.setup({ format = 'markdown' })
    vim.cmd.edit(path)
    vim.b.jupytext_async_write = false
    local before = plugin.get_json(path)
    vim.api.nvim_buf_set_lines(0, 1, 1, false, {
      'author:',
      '    - "Joane Smith"',
      '    - "John Smith"',
    })
    vim.cmd.write()
    local after = plugin.get_json(path)
    assert.are.same(before.metadata.kernelspec, after.metadata.kernelspec)
    local output_cell = vim.tbl_filter(function(cell)
      return vim.deep_equal(cell.source, before.cells[4].source)
    end, after.cells)[1]
    assert.are.same(before.cells[4].outputs, output_cell.outputs)
    vim.cmd('edit! ' .. path)
    local text = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), '\n')
    assert.is_truthy(text:find('Joane Smith'))
    assert.is_truthy(text:find('John Smith'))
    vim.cmd.write()
  end)

  it('refuses stray header text without overwriting the notebook', function()
    local path = util.notebooks() .. 'unpaired.ipynb'
    require('jupytext').setup({ format = 'markdown' })
    vim.cmd.edit(path)
    local original = vim.fn.readfile(path, 'b')
    vim.api.nvim_buf_set_lines(0, 1, 1, false, { 'stray text' })
    local ok, err = pcall(vim.cmd.write)
    assert.is_false(ok)
    assert.matches('Invalid YAML header at line 2', err)
    assert.is_true(vim.bo.modified)
    assert.are.same(original, vim.fn.readfile(path, 'b'))
    vim.cmd('bwipeout!')
  end)

  it('does not have jupytext metadata', function()
    local metadata = get_metadata(read_file(ipynb_file, true))
    assert.is_nil(metadata.jupytext)
  end)

  it('can be loaded', function()
    require('jupytext').setup({ format = 'markdown' })
    vim.cmd('edit ' .. ipynb_file)
    local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
    assert.are.same(lines[1], '---') -- YAML header, not JSON
  end)

  it('can be edited and retain outputs and pairings', function()
    require('jupytext').setup({ format = 'markdown', async_write = false })
    vim.cmd('edit ' .. ipynb_file)
    vim.cmd('%s/World//g')
    vim.cmd.write()
    local json = require('jupytext').get_json(ipynb_file)
    assert.is_nil(json.metadata.jupytext)
    assert.is_truthy(json.cells[4].source[1]:find('Hello'))
    assert.is_nil(json.cells[4].source[1]:find('World'))
    assert.is_true(#json.cells[4].outputs > 0)
  end)
end)
