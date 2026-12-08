/*
 * Copyright (c) 2024, 2026 TNO-ESI
 *
 * This program and the accompanying materials are made
 * available under the terms of the Eclipse Public License 2.0
 * which is available at https://www.eclipse.org/legal/epl-2.0/
 *
 * SPDX-License-Identifier: EPL-2.0
 */
package nl.esi.xtext.expressions.utilities;

import static nl.esi.xtext.types.utilities.TypeUtilities.getAllFields;

import java.util.List;
import java.util.function.Predicate;
import java.util.stream.Collectors;

import org.eclipse.emf.ecore.util.EcoreUtil;

import com.google.common.base.Predicates;

import nl.esi.xtext.expressions.expression.Expression;
import nl.esi.xtext.expressions.expression.TypeAnnotation;
import nl.esi.xtext.types.types.EnumTypeDecl;
import nl.esi.xtext.types.types.MapTypeConstructor;
import nl.esi.xtext.types.types.MapTypeDecl;
import nl.esi.xtext.types.types.RecordField;
import nl.esi.xtext.types.types.RecordTypeDecl;
import nl.esi.xtext.types.types.SimpleTypeDecl;
import nl.esi.xtext.types.types.Type;
import nl.esi.xtext.types.types.TypeDecl;
import nl.esi.xtext.types.types.TypeReference;
import nl.esi.xtext.types.types.VectorTypeConstructor;
import nl.esi.xtext.types.types.VectorTypeDecl;
import nl.esi.xtext.types.utilities.TypeUtilities;

public class ProposalHelper {
	public static String getTypeName(Type type) {
		return TypeUtilities.getTypeName(type);
	}
	
	public static String getTypeName(TypeAnnotation typeAnn) {
		final Type type = typeAnn.getType();
		if (type instanceof TypeReference) {
			return TypeUtilities.getTypeName(type.getType());
		} else if (type instanceof VectorTypeConstructor vecType) {
			return TypeUtilities.getTypeName(TypeUtilities.getElementType(vecType));
		} else if (type instanceof MapTypeConstructor) {
			return TypeUtilities.getTypeName(type).replaceFirst("^map<", "map.entry<");
		}
		return null;
	}

	public static String defaultValue(TypeAnnotation typeAnn, String targetName) throws UnsupportedTypeException {
		return createDefaultValueEntry(typeAnn.getType(), targetName, "", Predicates.alwaysTrue(), true);
	}

	public static String defaultValue(TypeAnnotation typeAnn, String targetName, Predicate<? super RecordField> filter) throws UnsupportedTypeException {
		return createDefaultValueEntry(typeAnn.getType(), targetName, "", filter, true);
	}

	public static String defaultValue(Type type, String targetName) throws UnsupportedTypeException {
		return createDefaultValue(type, targetName, "", Predicates.alwaysTrue(), false);
	}

	public static String defaultValue(Type type, String targetName, Predicate<? super RecordField> filter) throws UnsupportedTypeException {
		return createDefaultValue(type, targetName, "", filter, false);
	}

	/**
	 * Same as {@link #defaultValue(Type, String)}, but the caller states whether the type expected at the
	 * insertion point is known to the language (e.g. a variable's declared type, a record field, a
	 * vector/map element). If {@code expectedTypeKnown}, the type-less literals are used: {@code vec []},
	 * {@code map {}} and {@code rec { ... }}. Otherwise the explicit forms are used: {@code <T[]>[]},
	 * {@code <map<K,V>>{}} and {@code Type { ... }}. Callers should pass {@code true} only if
	 * {@code ExpressionsUtilities#expectedTypeOf} resolves a type at the insertion point; a function-call
	 * argument is not such a position for {@code rec}.
	 */
	public static String defaultValue(Type type, String targetName, boolean expectedTypeKnown) throws UnsupportedTypeException {
		return createDefaultValue(type, targetName, "", Predicates.alwaysTrue(), expectedTypeKnown);
	}

	/**
	 * Same as {@link #defaultValue(Type, String)} but for an insertion point whose expected type is known,
	 * see {@link #defaultValue(Type, String, boolean)}.
	 */
	public static String defaultValueOmittingAnnotation(Type type, String targetName) throws UnsupportedTypeException {
		return createDefaultValueEntry(type, targetName, "", Predicates.alwaysTrue(), true);
	}

	/**
	 * @see #defaultValueOmittingAnnotation(Type, String)
	 */
	public static String defaultValueOmittingAnnotation(Type type, String targetName, Predicate<? super RecordField> filter) throws UnsupportedTypeException {
		return createDefaultValueEntry(type, targetName, "", filter, true);
	}

	private static String createDefaultValue(Type type, String targetName, String indent, Predicate<? super RecordField> filter, boolean expectedTypeKnown) throws UnsupportedTypeException {
		if (type instanceof TypeReference) {
			return createDefaultValueEntry(type, targetName, indent, filter, expectedTypeKnown);
		} else if (type instanceof VectorTypeConstructor) {
			return expectedTypeKnown ? "vec []" : "<" + getTypeName(type) + ">[]";
		} else if (type instanceof MapTypeConstructor) {
			return expectedTypeKnown ? "map {}" : "<" + getTypeName(type) + ">{}";
		}
		throw new UnsupportedTypeException(type);
	}

	private static String createDefaultValueEntry(Type type, String targetName, String indent, Predicate<? super RecordField> filter, boolean expectedTypeKnown) throws UnsupportedTypeException {
		if (type instanceof TypeReference) {
			return createDefaultValue(type.getType(), targetName, indent, filter, expectedTypeKnown);
		} else if (type instanceof VectorTypeConstructor vecType) {
			if (vecType.getDimensions().size() > 1) {
				return createDefaultValue(getOuterDimension(vecType), null, indent, filter, expectedTypeKnown);
			}
			return createDefaultValue(type.getType(), targetName, indent, filter, expectedTypeKnown);
		} else if (type instanceof MapTypeConstructor mapType) {
			String key = createDefaultValue(type.getType(), null, indent, filter, expectedTypeKnown);
			String value = createDefaultValue(mapType.getValueType(), null, indent, filter, expectedTypeKnown);
			return key + " -> " + value;
		}
		throw new UnsupportedTypeException(type);
	}
	
	private static Type getOuterDimension(VectorTypeConstructor vectorType) {
		VectorTypeConstructor outerDimension = EcoreUtil.copy(vectorType);
		outerDimension.getDimensions().removeLast();
		return outerDimension;
	}

	private static String createDefaultValue(TypeDecl type, String targetName, String indent, Predicate<? super RecordField> filter, boolean expectedTypeKnown) throws UnsupportedTypeException {
		if (type instanceof SimpleTypeDecl simpleType) {
			// A declared default (e.g. "type AType based on int = 3") always takes precedence over both
			// the hardcoded built-in literals and recursing into the base type - mirroring
			// ExpressionsUtilities#createDefaultValue/#generateDefaultValue.
			Expression declared = ExpressionsUtilities.getDefaultValueExpression(simpleType);
			if (declared != null) return ExpressionsUtilities.serializeDeclaredDefaultValue(declared).toString();
			String literal = ExpressionsUtilities.builtInDefaultLiteral(simpleType.getName());
			if (literal != null) return literal;
			else if (simpleType.getBase() != null) return createDefaultValue(simpleType.getBase(), targetName, indent, filter, expectedTypeKnown);
			else return "\"\""; // Custom types without base and without declared default (e.g. type DateTime)
		} else if (type instanceof VectorTypeDecl) {
			return expectedTypeKnown ? "vec []" : "<" + TypeUtilities.getTypeName(type) + ">[]";
		} else if (type instanceof EnumTypeDecl enumType) {
			return String.format("%s::%s", enumType.getName(), enumType.getLiterals().get(0).getName());
		} else if (type instanceof MapTypeDecl) {
			return "map {}";
		} else if (type instanceof RecordTypeDecl recType) {
			List<RecordField> recFields = getAllFields(recType).stream().filter(filter).toList();
			if (recFields.size() > 1) {
				String fieldIndent = indent + "\t";
				String value = recFields.stream()
					.map(f -> String.format("%s%s = %s", fieldIndent, f.getName(), fieldDefaultValue(f, fieldIndent, filter)))
					.collect(Collectors.joining(",\n"));
				return String.format("%s {\n%s\n%s}", recordPrefix(type, expectedTypeKnown), value, indent);
			} else {
				String value = recFields.stream()
					.map(f -> String.format("%s = %s", f.getName(), fieldDefaultValue(f, indent, filter)))
					.collect(Collectors.joining(",\n"));
				return String.format("%s { %s }", recordPrefix(type, expectedTypeKnown), value);
			}
		} 
		
		throw new UnsupportedTypeException(type);
	}

	/**
	 * Record literals use the type-less {@code rec} keyword wherever the expected record type is known
	 * from the insertion point ({@code expectedTypeKnown}); otherwise the record type name is written explicitly.
	 * Record fields always have a known expected type, so nested records always use {@code rec}.
	 */
	private static String recordPrefix(TypeDecl type, boolean expectedTypeKnown) {
		return expectedTypeKnown ? "rec" : type.getName();
	}

	/**
	 * Returns the default value text for record field {@code f}: its own declared default
	 * ({@code RecordField.defaultValue}) if present, otherwise falls back to its type's default.
	 */
	private static String fieldDefaultValue(RecordField f, String indent, Predicate<? super RecordField> filter) {
		Expression declared = ExpressionsUtilities.getDefaultValueExpression(f);
		if (declared != null) {
			return ExpressionsUtilities.serializeDeclaredDefaultValue(declared).toString();
		}
		return createDefaultValue(f.getType(), f.getName(), indent, filter, true);
	}
}
