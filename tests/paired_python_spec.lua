local util = require('tests.test_util')
local get_metadata = require('jupytext').get_metadata
local read_file = require('jupytext').read_file

describe('a paired .ipynb python file', function()
  local notebooks = util.notebooks()
  print(notebooks)
  local ipynb_file = notebooks .. 'paired.ipynb'

  it('only prompts on a subsequent save if the notebook changed externally', function()
    local path = util.notebooks() .. 'paired.ipynb'
    local plugin = require('jupytext')
    plugin.setup({ format = 'script' })
    vim.cmd.edit(path)
    vim.b.jupytext_async_write = false
    local sync, getchar = plugin.sync, vim.fn.getchar
    local prompts = 0
    vim.fn.getchar = function()
      prompts = prompts + 1
      return string.byte('n')
    end
    -- Simulate --set-formats finishing in a later second without sleeping.
    plugin.sync = function(file, async, formats, done)
      sync(file, async, formats)
      local later = vim.uv.fs_stat(file).mtime.sec + 5
      vim.uv.fs_utime(file, later, later)
      if done then
        done({ code = 0 })
      end
    end
    local ok, err = pcall(function()
      vim.cmd.write()
      vim.cmd.write()
      assert.are.equal(0, prompts)
      local external = vim.fn.readfile(path)
      table.insert(external, ' ')
      vim.fn.writefile(external, path)
      local later = vim.b.mtime.sec + 5
      vim.uv.fs_utime(path, later, later)
      vim.cmd.write()
      assert.are.equal(1, prompts)
      assert.are.same(external, vim.fn.readfile(path))
    end)
    plugin.sync, vim.fn.getchar = sync, getchar
    assert(ok, err)
  end)

  it('serializes async saves and updates the original buffer after a switch', function()
    local path = util.notebooks() .. 'paired.ipynb'
    require('jupytext').setup({ format = 'script' })
    vim.cmd.edit(path)
    vim.b.jupytext_async_write = true
    local buf = vim.api.nvim_get_current_buf()
    vim.cmd('%s/World/First/g')
    vim.cmd.write()
    vim.cmd('%s/First/Second/g')
    vim.cmd.write()
    assert.is_true(vim.bo.modified)
    vim.cmd.new()
    assert.is_true(vim.wait(15000, function()
      return not vim.bo[buf].modified
    end))
    assert.is_nil(vim.b.mtime)
    assert.are.same(vim.uv.fs_stat(path).mtime, vim.b[buf].mtime)
    local json = require('jupytext').get_json(path)
    assert.is_truthy(json.cells[5].source[1]:find('Second'))
    assert.are.equal('ipynb,py:light,md:myst', json.metadata.jupytext.formats)
    vim.cmd.close()
  end)

  it('has jupytext metadata', function()
    local metadata = get_metadata(read_file(ipynb_file, true))
    assert.is_truthy(metadata.jupytext)
  end)

  it('can be loaded with automatic filetype "python"', function()
    require('jupytext').setup({ format = 'script' })
    vim.cmd('edit ' .. ipynb_file)
    local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
    assert.are.same(lines[1], '# ---') -- YAML header, not JSON
    assert.are.same(vim.bo.filetype, 'python')
  end)

  it('can be edited and retain outputs', function()
    require('jupytext').setup({ format = 'script', async_write = false })
    vim.cmd('edit ' .. ipynb_file)
    vim.cmd('%s/World//g')
    vim.cmd.write()
    local json = require('jupytext').get_json(ipynb_file)
    assert.are.same(json.metadata.jupytext.formats, 'ipynb,py:light,md:myst')
    assert.is_truthy(json.cells[5].source[1]:find('Hello'))
    assert.is_nil(json.cells[5].source[1]:find('World'))
    assert.is_true(#json.cells[5].outputs > 0)
  end)

  it('loses pairing and outputs when saved to different .ipynb file', function()
    require('jupytext').setup({ format = 'script', async_write = false })
    vim.cmd('edit ' .. ipynb_file)
    local outfile = notebooks .. 'paired_unpaired.ipynb'
    vim.cmd.write(outfile)
    local json = require('jupytext').get_json(outfile)
    assert.is_nil(json.metadata.jupytext)
    assert.is_true(#json.cells[5].outputs == 0)
  end)

  it('can be saved to a plain text file', function()
    require('jupytext').setup({ format = 'script', async_write = false })
    vim.cmd('edit ' .. ipynb_file)
    local outfile = notebooks .. 'paired_unpaired.py'
    vim.cmd.write(outfile)
    local text = require('jupytext').read_file(outfile)
    assert.is_true(text:sub(1, 5) == '# ---')
  end)

  it('loses pairing when saved with `autosync = false`', function()
    require('jupytext').setup({ format = 'script', async_write = false, autosync = false })
    vim.cmd('edit ' .. ipynb_file)
    vim.cmd.write()
    local json = require('jupytext').get_json(ipynb_file)
    assert.is_nil(json.metadata.jupytext)
    assert.is_true(#json.cells[5].outputs > 0)
  end)
end)
