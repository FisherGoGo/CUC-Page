// Guard the production import graph. Run with node --test tool/architecture.test.mjs.
import assert from 'node:assert/strict'
import { readdirSync, readFileSync } from 'node:fs'
import { posix as path } from 'node:path'
import test from 'node:test'

const root = new URL('../lib/', import.meta.url)
const files = readdirSync(root, { recursive: true })
  .filter(name => name.endsWith('.dart'))
  .map(name => name.replaceAll('\\', '/'))
const graph = new Map(files.map(name => [name, []]))
const directives = /^\s*(?:import|export|part)\s+(r?['"][^;]*);/gm
const isUI = uri => /^(?:dart:ui|package:material_ui\/|package:flutter\/(?!foundation|services))/.test(uri)
const domain = /^features\/[^/]+\/domain\//
const service = /^features\/[^/]+\/(?:application|data)\//

for (const name of files) {
  // The generated reader bundle is JavaScript inside Dart strings.
  if (name === 'generated/readers.g.dart') continue
  const code = readFileSync(new URL(name, root), 'utf8')
  for (const [, statement] of code.matchAll(directives)) {
    for (const [, uri] of statement.matchAll(/['"]([^'"]+)['"]/g)) {
      const target = uri.startsWith('package:cuc_page/') ? uri.slice('package:cuc_page/'.length)
        : uri.includes(':') ? uri : path.join(path.dirname(name), uri)
      graph.get(name).push(target)
    }
  }
}

function boundary(name, target) {
  if (target.startsWith('../') || target.includes('/legacy/')) return 'lib cannot use tool or legacy files'
  if (name.startsWith('core/') && (/^(app|features|shared)\//.test(target) || isUI(target))) {
    return 'core may only depend on platform services, primitives and generated contracts'
  }
  if (/^(features|shared)\//.test(name) && /^(app|core\/platform|generated)\//.test(target)) {
    return 'UI must use a typed interface instead of an app or native reader'
  }
  if (domain.test(name) && !(domain.test(target) || /^core\/(time|data|format)[/.]/.test(target) ||
      /^dart:(core|collection|convert|math|typed_data|async)$/.test(target))) {
    return 'domain logic must be pure Dart'
  }
  if (service.test(name) && (target.includes('/presentation/') || isUI(target))) {
    return 'data and application code must not depend on widgets'
  }
  if (name.startsWith('shared/') && target.startsWith('features/') && !domain.test(target)) {
    return 'shared components may only use domain types from features'
  }
  if (target.startsWith('generated/') && !name.startsWith('core/')) return 'use the core API for generated code'
  return null
}

test('all production dependencies respect module boundaries', () => {
  const violations = []
  for (const [name, edges] of graph) {
    for (const target of edges) {
      const error = boundary(name, target)
      if (error) violations.push(name + ' -> ' + target + ': ' + error)
      else if (!target.includes(':') && !graph.has(target)) violations.push('missing: ' + target)
    }
  }
  assert.ok(graph.get('main.dart')?.length > 0)
  assert.deepEqual(violations, [])
})

test('no import or export cycles in lib', () => {
  const visited = new Set(), stack = new Set()
  function visit(name) {
    if (stack.has(name)) assert.fail([...stack, name].join(' -> '))
    if (visited.has(name) || !graph.has(name)) return
    stack.add(name)
    for (const next of graph.get(name)) visit(next)
    stack.delete(name)
    visited.add(name)
  }
  for (const name of graph.keys()) visit(name)
})

test('guard rejects accidental feature-to-app and domain-to-widget imports', () => {
  assert.ok(boundary('features/tasks/presentation/example.dart', 'app/sync/campus_sync.dart'))
  assert.ok(boundary('features/tasks/domain/example.dart', 'package:flutter/material.dart'))
  assert.ok(boundary('core/new.dart', 'features/tasks/domain/example.dart'))
  assert.ok(boundary('main.dart', '../tool/legacy/example.dart'))
  assert.equal(boundary('features/tasks/domain/example.dart', 'core/data/json.dart'), null)
})
