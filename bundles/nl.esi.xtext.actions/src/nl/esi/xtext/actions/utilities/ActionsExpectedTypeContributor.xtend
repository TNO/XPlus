/**
 * Copyright (c) 2024, 2026 TNO-ESI
 *
 * This program and the accompanying materials are made
 * available under the terms of the Eclipse Public License 2.0
 * which is available at https://www.eclipse.org/legal/epl-2.0/
 *
 * SPDX-License-Identifier: EPL-2.0
 */
package nl.esi.xtext.actions.utilities

import nl.esi.xtext.actions.actions.AssignmentAction
import nl.esi.xtext.actions.actions.RecordFieldAssignmentAction
import nl.esi.xtext.expressions.expression.Expression
import nl.esi.xtext.expressions.expression.ExpressionRecordAccess
import nl.esi.xtext.expressions.utilities.ExpressionsUtilities.ExpectedTypeContributor
import nl.esi.xtext.types.types.TypeObject
import org.eclipse.emf.ecore.EObject

import static extension nl.esi.xtext.types.utilities.TypeUtilities.*

/**
 * Provides the expected type of the right-hand side of an assignment, so that type-less literals
 * ({@code rec {..}}, {@code vec []}, {@code map {}}) resolve there:
 * <ul>
 * <li>{@code x := ...}: the type of the variable {@code x}</li>
 * <li>{@code x.f := ...}: the type of the field {@code f}</li>
 * </ul>
 * Only uses cross-references (never {@code typeOf} of the expression), so it is call- and cycle-safe.
 */
class ActionsExpectedTypeContributor implements ExpectedTypeContributor {
    override TypeObject expectedType(EObject container, Expression e) {
        return switch (container) {
            AssignmentAction case container.exp === e:
                container.assignment?.type?.typeObject
            RecordFieldAssignmentAction case container.exp === e && container.fieldAccess instanceof ExpressionRecordAccess:
                (container.fieldAccess as ExpressionRecordAccess).field?.type?.typeObject
            default:
                null
        }
    }
}
